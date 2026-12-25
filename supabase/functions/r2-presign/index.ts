import { serve } from "https://deno.land/std@0.208.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const MAX_FILE_BYTES = 500 * 1024 * 1024; // 500 MB

function toHex(buffer: ArrayBuffer): string {
  return Array.from(new Uint8Array(buffer))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

async function sha256Hex(data: string): Promise<string> {
  const hash = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(data),
  );
  return toHex(hash);
}

async function hmacSha256(
  key: Uint8Array | ArrayBuffer,
  data: string,
): Promise<ArrayBuffer> {
  const cryptoKey = await crypto.subtle.importKey(
    "raw",
    key,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  return crypto.subtle.sign("HMAC", cryptoKey, new TextEncoder().encode(data));
}

async function buildPresignedUrl(params: {
  method: "PUT" | "GET";
  accountId: string;
  accessKeyId: string;
  secretAccessKey: string;
  bucket: string;
  objectKey: string;
  expiresInSeconds: number;
}): Promise<string> {
  const {
    method,
    accountId,
    accessKeyId,
    secretAccessKey,
    bucket,
    objectKey,
    expiresInSeconds,
  } = params;

  const host = `${accountId}.r2.cloudflarestorage.com`;
  const encodedKey = objectKey
    .split("/")
    .map((seg) => encodeURIComponent(seg))
    .join("/");
  const canonicalUri = `/${bucket}/${encodedKey}`;

  const now = new Date();
  const amzDate = now.toISOString().replace(/[:-]|\.\d{3}/g, "");
  const dateStamp = amzDate.slice(0, 8);
  const region = "auto";
  const service = "s3";
  const credentialScope = `${dateStamp}/${region}/${service}/aws4_request`;

  const queryEntries: [string, string][] = [
    ["X-Amz-Algorithm", "AWS4-HMAC-SHA256"],
    ["X-Amz-Credential", `${accessKeyId}/${credentialScope}`],
    ["X-Amz-Date", amzDate],
    ["X-Amz-Expires", String(expiresInSeconds)],
    ["X-Amz-SignedHeaders", "host"],
  ];
  queryEntries.sort((a, b) => a[0].localeCompare(b[0]));

  const canonicalQuery = queryEntries
    .map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(v)}`)
    .join("&");

  const canonicalHeaders = `host:${host}\n`;
  const canonicalRequest = [
    method,
    canonicalUri,
    canonicalQuery,
    canonicalHeaders,
    "host",
    "UNSIGNED-PAYLOAD",
  ].join("\n");

  const stringToSign = [
    "AWS4-HMAC-SHA256",
    amzDate,
    credentialScope,
    await sha256Hex(canonicalRequest),
  ].join("\n");

  const kDate = await hmacSha256(
    new TextEncoder().encode(`AWS4${secretAccessKey}`),
    dateStamp,
  );
  const kRegion = await hmacSha256(kDate, region);
  const kService = await hmacSha256(kRegion, service);
  const kSigning = await hmacSha256(kService, "aws4_request");
  const signature = toHex(await hmacSha256(kSigning, stringToSign));

  return `https://${host}${canonicalUri}?${canonicalQuery}&X-Amz-Signature=${signature}`;
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_ANON_KEY") ?? "",
      { global: { headers: { Authorization: authHeader } } },
    );

    const {
      data: { user },
      error: authErr,
    } = await supabase.auth.getUser();
    if (authErr || !user) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const accountId = Deno.env.get("R2_ACCOUNT_ID") ?? "";
    const accessKeyId = Deno.env.get("R2_ACCESS_KEY_ID") ?? "";
    const secretAccessKey = Deno.env.get("R2_SECRET_ACCESS_KEY") ?? "";
    const bucket = Deno.env.get("R2_BUCKET_NAME") ?? "quest-files";
    const publicBaseUrl = (Deno.env.get("R2_PUBLIC_BASE_URL") ?? "").replace(
      /\/+$/,
      "",
    );

    if (!accountId || !accessKeyId || !secretAccessKey) {
      return new Response(
        JSON.stringify({ error: "R2 storage is not configured" }),
        {
          status: 503,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const body = await req.json();
    const action = body.action === "get" ? "get" : "put";

    if (action === "get") {
      const objectKey = String(body.objectKey ?? "").trim();
      if (!objectKey || !objectKey.startsWith("rooms/")) {
        return new Response(JSON.stringify({ error: "Invalid objectKey" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const downloadUrl = await buildPresignedUrl({
        method: "GET",
        accountId,
        accessKeyId,
        secretAccessKey,
        bucket,
        objectKey,
        expiresInSeconds: 3600,
      });
      return new Response(
        JSON.stringify({ downloadUrl, expiresIn: 3600 }),
        { headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    // PUT presign: organize strictly under rooms/<roomId>/<YYYY>/<MM>/<uuid>_<fileName>
    const rawRoomId = String(body.roomId ?? "").trim();
    const safeRoomId = rawRoomId.replace(/[^a-zA-Z0-9_-]/g, "");
    if (!safeRoomId) {
      return new Response(JSON.stringify({ error: "roomId is required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const fileSize = Number(body.fileSize ?? 0);
    if (fileSize > MAX_FILE_BYTES) {
      return new Response(
        JSON.stringify({ error: "File exceeds 500 MB limit" }),
        {
          status: 413,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const rawName = String(body.fileName ?? "file.bin").trim();
    const safeName =
      rawName.replace(/[^a-zA-Z0-9._-]/g, "_").slice(-120) || "file.bin";
    const now = new Date();
    const yyyy = now.getUTCFullYear();
    const mm = String(now.getUTCMonth() + 1).padStart(2, "0");
    const uniqueId = crypto.randomUUID().slice(0, 8);
    const objectKey = `rooms/${safeRoomId}/${yyyy}/${mm}/${uniqueId}_${safeName}`;

    const uploadUrl = await buildPresignedUrl({
      method: "PUT",
      accountId,
      accessKeyId,
      secretAccessKey,
      bucket,
      objectKey,
      expiresInSeconds: 900,
    });

    const publicUrl = publicBaseUrl
      ? `${publicBaseUrl}/${objectKey}`
      : await buildPresignedUrl({
          method: "GET",
          accountId,
          accessKeyId,
          secretAccessKey,
          bucket,
          objectKey,
          expiresInSeconds: 7 * 24 * 3600,
        });

    return new Response(
      JSON.stringify({
        uploadUrl,
        objectKey,
        publicUrl,
        expiresIn: 900,
      }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  } catch (err) {
    return new Response(
      JSON.stringify({ error: String(err) }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  }
});
