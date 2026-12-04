// Formato das mensagens de push. Só dados fictícios; a rede é falsa.
import { buildFcmMessage, sendPushToUser } from "./push.ts";

function assertEquals(actual: unknown, expected: unknown, what = "") {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a !== e) throw new Error(`${what}\n esperado ${e}\n obtido   ${a}`);
}

const note = {
  title: "Título fictício",
  body: "Corpo fictício",
  data: { type: "check_in_submitted", check_in_id: "c-1" },
};

const current = { token: "t-1", platform: "android", push_format: 2 };

/// O formato de antes: o sistema mostra sozinho.
const legacy = (token: string) => ({
  token,
  notification: { title: note.title, body: note.body },
  data: note.data,
  android: {
    priority: "high",
    notification: { icon: "ic_notification", color: "#00B2A9" },
  },
  apns: { payload: { aps: { sound: "default", badge: 1 } } },
});

Deno.test("android novo: só dados, prioridade alta e destinatário", () => {
  assertEquals(
    buildFcmMessage(current, "perfil-1", note),
    {
      token: "t-1",
      data: {
        type: "check_in_submitted",
        check_in_id: "c-1",
        title: "Título fictício",
        body: "Corpo fictício",
        recipient_profile_id: "perfil-1",
      },
      android: { priority: "high" },
    },
  );
});

Deno.test("android: dados do chamador não trocam o destinatário", () => {
  const message = buildFcmMessage(
    current,
    "perfil-1",
    { title: "t", body: "b", data: { recipient_profile_id: "outro", title: "x" } },
  );
  assertEquals(message.data, {
    recipient_profile_id: "perfil-1",
    title: "t",
    body: "b",
  });
});

Deno.test("android antigo (sem formato ou menor que 2): como antes", () => {
  for (const push_format of [undefined, null, 1]) {
    assertEquals(
      buildFcmMessage(
        { token: "t-2", platform: "android", push_format },
        "perfil-1",
        note,
      ),
      legacy("t-2"),
      String(push_format),
    );
  }
});

Deno.test("ios e web: como antes, mesmo informando formato 2", () => {
  for (const platform of ["ios", "web"]) {
    assertEquals(
      buildFcmMessage({ token: "t-3", platform, push_format: 2 }, "perfil-1", note),
      legacy("t-3"),
      platform,
    );
  }
});

Deno.test("envio: lê plataforma e formato e manda o de cada aparelho", async () => {
  const pair = await crypto.subtle.generateKey(
    {
      name: "RSASSA-PKCS1-v1_5",
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: "SHA-256",
    },
    true,
    ["sign", "verify"],
  );
  const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  const pem = `-----BEGIN PRIVATE KEY-----\n${btoa(String.fromCharCode(...der))}\n-----END PRIVATE KEY-----\n`;

  const rows = [
    { token: "android-novo", platform: "android", push_format: 2 },
    { token: "android-antigo", platform: "android", push_format: null },
    { token: "ios-ficticio", platform: "ios", push_format: 2 },
  ];
  let selected = "";
  const client = {
    from: () => ({
      select: (columns: string) => {
        selected = columns;
        return { eq: () => Promise.resolve({ data: rows, error: null }) };
      },
    }),
  } as unknown as Parameters<typeof sendPushToUser>[0];

  const sent: Record<string, Record<string, unknown>> = {};
  const realFetch = globalThis.fetch;
  const before = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
  globalThis.fetch = ((url: string, init: RequestInit) => {
    if (url.includes("oauth2")) {
      return Promise.resolve(Response.json({ access_token: "ficticio" }));
    }
    const { message } = JSON.parse(init.body as string);
    sent[message.token] = message;
    return Promise.resolve(Response.json({}));
  }) as typeof fetch;
  try {
    Deno.env.set(
      "FIREBASE_SERVICE_ACCOUNT",
      JSON.stringify({ project_id: "p", client_email: "x@ficticio.test", private_key: pem }),
    );
    await sendPushToUser(client, "perfil-1", note);
  } finally {
    globalThis.fetch = realFetch;
    before === undefined
      ? Deno.env.delete("FIREBASE_SERVICE_ACCOUNT")
      : Deno.env.set("FIREBASE_SERVICE_ACCOUNT", before);
  }

  assertEquals(selected, "token, platform, push_format");
  assertEquals("notification" in sent["android-novo"], false);
  assertEquals(
    (sent["android-novo"].data as Record<string, string>).recipient_profile_id,
    "perfil-1",
  );
  assertEquals(sent["android-antigo"], legacy("android-antigo"));
  assertEquals("notification" in sent["ios-ficticio"], true);
});
