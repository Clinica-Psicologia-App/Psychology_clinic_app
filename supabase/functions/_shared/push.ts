import { createServiceClient } from "./supabase.ts";

export type PushNotification = {
  title: string;
  body: string;
  data?: Record<string, string>;
};

export type PushDevice = {
  token: string;
  platform: string;
  push_format?: number | null;
};

type ServiceAccount = {
  project_id: string;
  client_email: string;
  private_key: string;
};

/** Converte um PEM PKCS#8 para DER usando indexOf/slice (suporta formato de linha única ou multilinha). */
function pemToDer(pem: string): Uint8Array<ArrayBuffer> {
  const BEGIN = "-----BEGIN PRIVATE KEY-----";
  const END = "-----END PRIVATE KEY-----";
  const raw = String(pem ?? "");
  const start = raw.indexOf(BEGIN);
  const end = raw.indexOf(END);
  let inner = start !== -1 && end > start ? raw.slice(start + BEGIN.length, end) : raw;

  // Remove whitespace char a char (sem regex) — mantém apenas chars base64 visíveis
  let b64 = "";
  for (let i = 0; i < inner.length; i++) {
    const c = inner.charCodeAt(i);
    if (c > 32 && c < 127) b64 += inner[i]; // descarta \n \r \t espaço e controles
  }

  if (!b64) return new Uint8Array(0);

  // Tabela de lookup base64 (inline para evitar dependência de constante de módulo)
  const B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  const lut = new Uint8Array(256).fill(255);
  for (let i = 0; i < B64.length; i++) lut[B64.charCodeAt(i)] = i;

  const pad = b64.endsWith("==") ? 2 : b64.endsWith("=") ? 1 : 0;
  const len = b64.length;
  const out = new Uint8Array(Math.floor((len * 3) / 4) - pad);
  let idx = 0;
  for (let i = 0; i < len; i += 4) {
    const a = lut[b64.charCodeAt(i)];
    const b = lut[b64.charCodeAt(i + 1)];
    const c = b64[i + 2] === "=" ? 0 : lut[b64.charCodeAt(i + 2)];
    const d = b64[i + 3] === "=" ? 0 : lut[b64.charCodeAt(i + 3)];
    if (idx < out.length) out[idx++] = (a << 2) | (b >> 4);
    if (b64[i + 2] !== "=" && idx < out.length) out[idx++] = ((b & 0xf) << 4) | (c >> 2);
    if (b64[i + 3] !== "=" && idx < out.length) out[idx++] = ((c & 0x3) << 6) | d;
  }
  return out;
}

function b64url(s: string): string {
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=/g, "");
}

function uint8ToB64url(bytes: Uint8Array): string {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=/g, "");
}

// Nos logs entram só contagens, plataforma e código ou tipo do erro: nunca
// token (nem pedaço), id de perfil, e-mail, mensagem ou corpo de erro, que podem
// repetir qualquer um deles.

/// Só o que tem cara de código; qualquer outra coisa vira "desconhecido".
function logCode(value: unknown): string {
  return typeof value === "string" && /^[A-Za-z0-9_]{1,40}$/.test(value)
    ? value
    : "desconhecido";
}

function errorKind(error: unknown): string {
  return logCode(error instanceof Error ? error.name : undefined);
}

/// Status e código de uma recusa do FCM.
async function fcmErrorCode(res: Response): Promise<string> {
  try {
    const { error } = await res.json();
    const detail = error?.details?.find((d: { errorCode?: unknown }) => d?.errorCode);
    return `${res.status} ${logCode(detail?.errorCode ?? error?.status)}`;
  } catch {
    return `${res.status} desconhecido`;
  }
}

async function fcmAccessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const payload = b64url(
    JSON.stringify({
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    }),
  );

  const sigInput = `${header}.${payload}`;
  const der = pemToDer(sa.private_key);

  const cryptoKey = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );

  const sigBuf = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    cryptoKey,
    new TextEncoder().encode(sigInput),
  );

  const jwt = `${sigInput}.${uint8ToB64url(new Uint8Array(sigBuf))}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  const json = await res.json();
  if (!json.access_token) {
    console.error(`[push] OAuth failed status=${res.status} code=${logCode(json.error)}`);
    throw new Error("FCM OAuth failed");
  }
  return json.access_token as string;
}

/// Mensagem do FCM para um aparelho.
///
/// Android com `push_format` 2 ou mais recebe **só dados**: o app confere se
/// `recipient_profile_id` é quem está logado antes de mostrar (com bloco
/// `notification`, o sistema mostraria sozinho). APK anterior não informa o
/// formato e continua recebendo como antes, assim como iOS e web.
export function buildFcmMessage(
  device: PushDevice,
  userId: string,
  notification: PushNotification,
) {
  if (device.platform === "android" && (device.push_format ?? 0) >= 2) {
    return {
      token: device.token,
      data: {
        ...(notification.data ?? {}),
        title: notification.title,
        body: notification.body,
        recipient_profile_id: userId,
      },
      android: { priority: "high" },
    };
  }
  return {
    token: device.token,
    notification: { title: notification.title, body: notification.body },
    data: notification.data ?? {},
    android: {
      priority: "high",
      notification: {
        icon: "ic_notification",
        color: "#00B2A9",
      },
    },
    apns: {
      payload: { aps: { sound: "default", badge: 1 } },
    },
  };
}

/// Envia push para todos os dispositivos registrados de um usuário.
/// Falha silenciosamente — nunca interrompe o fluxo principal.
export async function sendPushToUser(
  serviceClient: ReturnType<typeof createServiceClient>,
  userId: string,
  notification: PushNotification,
): Promise<void> {
  const saJson = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
  if (!saJson) {
    console.error("[push] FIREBASE_SERVICE_ACCOUNT secret not found");
    return;
  }

  let sa: ServiceAccount;
  try {
    sa = JSON.parse(saJson);
  } catch (e) {
    console.error(`[push] failed to parse FIREBASE_SERVICE_ACCOUNT type=${errorKind(e)}`);
    return;
  }

  const { data: tokens, error: tokensError } = await serviceClient
    .from("device_tokens")
    .select("token, platform, push_format")
    .eq("profile_id", userId);

  if (tokensError) {
    console.error(`[push] failed to query device_tokens code=${logCode(tokensError.code)}`);
    return;
  }

  if (!tokens?.length) {
    console.log("[push] total=0");
    return;
  }

  let accessToken: string;
  try {
    accessToken = await fcmAccessToken(sa);
  } catch (e) {
    console.error(`[push] failed to get FCM access token type=${errorKind(e)}`);
    return;
  }

  const results = await Promise.allSettled(
    tokens.map(async (row: PushDevice) => {
      const res = await fetch(
        `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            message: buildFcmMessage(row, userId, notification),
          }),
        },
      );
      if (!res.ok) {
        console.error(
          `[push] FCM error platform=${logCode(row.platform)} code=${await fcmErrorCode(res)}`,
        );
      }
      return res.ok;
    }),
  );

  let sent = 0;
  for (const [i, result] of results.entries()) {
    if (result.status === "fulfilled") {
      if (result.value) sent++;
    } else {
      console.error(
        `[push] send failed platform=${logCode(tokens[i].platform)} type=${errorKind(result.reason)}`,
      );
    }
  }
  console.log(`[push] total=${tokens.length} sent=${sent} failed=${tokens.length - sent}`);
}
