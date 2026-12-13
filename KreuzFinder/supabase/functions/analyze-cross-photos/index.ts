import { gps } from "exifr";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const allowedCrossTypes = [
  "Feldkreuz",
  "Flurkreuz",
  "Wegekreuz",
  "Marterl",
  "Bildstock",
  "Kapelle",
  "Sonstiges",
];
const allowedMaterials = ["Holz", "Stein", "Metall"];
const allowedImageTypes = new Set([
  "image/jpeg",
  "image/png",
  "image/webp",
  "image/heic",
  "image/heif",
]);
const maxImages = 5;
const maxImageBytes = 8 * 1024 * 1024;
const maxTotalBytes = 8 * 1024 * 1024;

type PhotoInput = {
  mimeType: string;
  base64: string;
  bytes: Uint8Array;
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function decodeBase64(value: string): Uint8Array {
  const binary = atob(value);
  const bytes = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1) {
    bytes[index] = binary.charCodeAt(index);
  }
  return bytes;
}

function distanceMeters(
  first: { latitude: number; longitude: number },
  second: { latitude: number; longitude: number },
): number {
  const radians = (degrees: number) => degrees * Math.PI / 180;
  const latitudeDelta = radians(second.latitude - first.latitude);
  const longitudeDelta = radians(second.longitude - first.longitude);
  const a = Math.sin(latitudeDelta / 2) ** 2 +
    Math.cos(radians(first.latitude)) *
      Math.cos(radians(second.latitude)) *
      Math.sin(longitudeDelta / 2) ** 2;
  return 6_371_000 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

async function findMunicipality(
  coordinates: { latitude: number; longitude: number }[],
  warnings: string[],
): Promise<string | null> {
  if (coordinates.length === 0) {
    warnings.push(
      "Keine EXIF-GPS-Daten gefunden; die Gemeinde wurde nicht ermittelt.",
    );
    return null;
  }
  const first = coordinates[0];
  if (coordinates.some((point) => distanceMeters(first, point) > 1_000)) {
    warnings.push(
      "Die Fotos enthalten unterschiedliche GPS-Standorte; die Gemeinde wurde nicht ermittelt.",
    );
    return null;
  }
  const location = coordinates.reduce(
    (sum, point) => ({
      latitude: sum.latitude + point.latitude / coordinates.length,
      longitude: sum.longitude + point.longitude / coordinates.length,
    }),
    { latitude: 0, longitude: 0 },
  );
  const url = new URL("https://nominatim.openstreetmap.org/reverse");
  url.searchParams.set("format", "jsonv2");
  url.searchParams.set("addressdetails", "1");
  url.searchParams.set("zoom", "10");
  url.searchParams.set("lat", String(location.latitude));
  url.searchParams.set("lon", String(location.longitude));

  try {
    const response = await fetch(url, {
      headers: {
        "Accept-Language": "de",
        "User-Agent": "KreuzFinder/1.0 (kellerer@web.de)",
      },
      signal: AbortSignal.timeout(8_000),
    });
    if (!response.ok) {
      warnings.push(
        "OpenStreetMap Nominatim konnte die Gemeinde nicht ermitteln.",
      );
      return null;
    }
    const result = await response.json();
    const address = result?.address;
    if (address == null || typeof address !== "object") {
      warnings.push(
        "OpenStreetMap Nominatim lieferte keine Gemeindeangabe.",
      );
      return null;
    }
    const municipality = [
      address.municipality,
      address.city,
      address.town,
      address.village,
      address.hamlet,
    ].find((value) => typeof value === "string" && value.trim().length > 0);
    if (municipality == null) {
      warnings.push(
        "OpenStreetMap Nominatim lieferte keine Gemeindeangabe.",
      );
      return null;
    }
    return municipality.trim();
  } catch {
    warnings.push(
      "Die Gemeinde konnte über OpenStreetMap Nominatim nicht ermittelt werden.",
    );
    return null;
  }
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: "Nur POST-Anfragen sind erlaubt." }, 405);
  }

  const authorization = request.headers.get("authorization");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!authorization || !supabaseUrl || !anonKey) {
    return jsonResponse(
      { error: "Eine angemeldete Supabase-Sitzung ist erforderlich." },
      401,
    );
  }
  const authResponse = await fetch(`${supabaseUrl}/auth/v1/user`, {
    headers: { apikey: anonKey, authorization },
  });
  if (!authResponse.ok) {
    return jsonResponse(
      { error: "Eine angemeldete Supabase-Sitzung ist erforderlich." },
      401,
    );
  }

  const geminiApiKey = Deno.env.get("GEMINI_API_KEY");
  if (!geminiApiKey) {
    return jsonResponse(
      { error: "Der Gemini-API-Schlüssel ist in Supabase nicht eingerichtet." },
      503,
    );
  }

  let body: unknown;
  try {
    const rawBody = await request.text();
    if (rawBody.length > 12_000_000) {
      return jsonResponse(
        { error: "Die ausgewählten Fotos sind zu groß für eine Anfrage." },
        413,
      );
    }
    body = JSON.parse(rawBody);
  } catch {
    return jsonResponse({ error: "Ungültige JSON-Anfrage." }, 400);
  }

  if (
    body == null ||
    typeof body !== "object" ||
    !Array.isArray((body as Record<string, unknown>).images)
  ) {
    return jsonResponse({ error: "Es wurden keine Fotos übergeben." }, 400);
  }
  const rawImages = (body as { images: unknown[] }).images;
  if (rawImages.length === 0 || rawImages.length > maxImages) {
    return jsonResponse(
      { error: `Pro Anfrage sind 1 bis ${maxImages} Fotos erlaubt.` },
      400,
    );
  }

  const warnings: string[] = [];
  const images: PhotoInput[] = [];
  const coordinates: { latitude: number; longitude: number }[] = [];
  let totalBytes = 0;
  try {
    for (const rawImage of rawImages) {
      if (
        rawImage == null ||
        typeof rawImage !== "object" ||
        typeof (rawImage as Record<string, unknown>).mimeType !== "string" ||
        typeof (rawImage as Record<string, unknown>).base64 !== "string"
      ) {
        return jsonResponse({ error: "Ein Foto hat ein ungültiges Format." }, 400);
      }
      const { mimeType, base64 } = rawImage as {
        mimeType: string;
        base64: string;
      };
      if (!allowedImageTypes.has(mimeType)) {
        return jsonResponse({ error: "Dieses Bildformat wird nicht unterstützt." }, 415);
      }
      const bytes = decodeBase64(base64);
      if (bytes.length === 0 || bytes.length > maxImageBytes) {
        return jsonResponse({ error: "Ein Foto ist leer oder zu groß." }, 413);
      }
      totalBytes += bytes.length;
      if (totalBytes > maxTotalBytes) {
        return jsonResponse(
          { error: "Die ausgewählten Fotos sind insgesamt zu groß." },
          413,
        );
      }
      images.push({ mimeType, base64, bytes });
      try {
        const point = await gps(bytes);
        if (
          point != null &&
          Number.isFinite(point.latitude) &&
          Number.isFinite(point.longitude) &&
          Math.abs(point.latitude) <= 90 &&
          Math.abs(point.longitude) <= 180
        ) {
          coordinates.push({
            latitude: point.latitude,
            longitude: point.longitude,
          });
        }
      } catch {
        warnings.push("GPS-Daten eines Fotos konnten nicht gelesen werden.");
      }
    }
  } catch {
    return jsonResponse({ error: "Ein Foto ist beschädigt oder ungültig." }, 400);
  }

  const parts = [
    {
      text:
        `Analysiere ${images.length} Foto(s) desselben religiösen Kleindenkmals. ` +
        "Bestimme ausschließlich den sichtbaren Kreuztyp und das hauptsächlich " +
        "erkennbare Material. Verwende für Kreuztyp nur eine dieser exakten " +
        `Bezeichnungen: ${allowedCrossTypes.join(", ")}. Verwende für Material ` +
        `nur: ${allowedMaterials.join(", ")}. Wenn ein Merkmal nicht klar ` +
        "erkennbar ist, gib dafür einen leeren String und eine confidence von 0 " +
        "zurück. Erfinde keine Angaben und rate nicht aus dem Aufnahmeort. " +
        "Antworte ausschließlich als JSON mit crossType, crossTypeConfidence, " +
        "material und materialConfidence.",
    },
    ...images.map((image) => ({
      inline_data: { mime_type: image.mimeType, data: image.base64 },
    })),
  ];

  let geminiResponse: Response;
  try {
    geminiResponse = await fetch(
      "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent",
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": geminiApiKey,
        },
        body: JSON.stringify({
          contents: [{ role: "user", parts }],
          generationConfig: { responseMimeType: "application/json" },
        }),
        signal: AbortSignal.timeout(30_000),
      },
    );
  } catch {
    return jsonResponse(
      { error: "Google Gemini ist derzeit nicht erreichbar." },
      502,
    );
  }
  if (!geminiResponse.ok) {
    return jsonResponse(
      { error: "Google Gemini konnte die Fotos nicht analysieren." },
      geminiResponse.status === 429 ? 429 : 502,
    );
  }

  let analysis: Record<string, unknown>;
  try {
    const response = await geminiResponse.json();
    const text = response?.candidates?.[0]?.content?.parts
      ?.find((part: { text?: unknown }) => typeof part.text === "string")?.text;
    if (typeof text !== "string") throw new Error("Missing JSON response.");
    analysis = JSON.parse(text);
  } catch {
    return jsonResponse(
      { error: "Google Gemini lieferte keine gültige Analyse." },
      502,
    );
  }

  const rawCrossType = analysis.crossType;
  const rawMaterial = analysis.material;
  const crossTypeConfidence = Number(analysis.crossTypeConfidence);
  const materialConfidence = Number(analysis.materialConfidence);
  const crossType = typeof rawCrossType === "string" &&
      allowedCrossTypes.includes(rawCrossType)
    ? rawCrossType
    : "";
  const material = typeof rawMaterial === "string" &&
      allowedMaterials.includes(rawMaterial)
    ? rawMaterial
    : "";
  if (
    !Number.isFinite(crossTypeConfidence) ||
    !Number.isFinite(materialConfidence)
  ) {
    return jsonResponse(
      { error: "Google Gemini lieferte ungültige Sicherheitswerte." },
      502,
    );
  }

  const municipality = await findMunicipality(coordinates, warnings);
  return jsonResponse({
    crossType,
    crossTypeConfidence: Math.min(1, Math.max(0, crossTypeConfidence)),
    material,
    materialConfidence: Math.min(1, Math.max(0, materialConfidence)),
    municipality,
    warnings: [...new Set(warnings)],
  });
});
