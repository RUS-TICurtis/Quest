const DEFAULT_ORIGIN = "https://questrun-one.vercel.app";

const ALLOWED_ORIGINS = new Set([
  "https://questrun-one.vercel.app",
  "https://qwst.run",
  "https://www.qwst.run",
]);

export function getCorsHeaders(req?: Request): Record<string, string> {
  const origin = req?.headers.get("origin") ?? "";
  const isLocal =
    origin.startsWith("http://localhost:") ||
    origin.startsWith("http://127.0.0.1:");
  const allowedOrigin =
    ALLOWED_ORIGINS.has(origin) || isLocal ? origin : DEFAULT_ORIGIN;

  return {
    "Access-Control-Allow-Origin": allowedOrigin,
    "Access-Control-Allow-Headers":
      "authorization, x-client-info, apikey, content-type",
    "Vary": "Origin",
  };
}

export const corsHeaders = {
  "Access-Control-Allow-Origin": DEFAULT_ORIGIN,
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};
