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

/// Chave descartável, só para o envio assinar.
async function fakePem(): Promise<string> {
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
  return pem;
}

Deno.test("envio: lê plataforma e formato e manda o de cada aparelho", async () => {
  const pem = await fakePem();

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

const _token = "TOKEN-FICTICIO-abcdefghijklmnopqrstuvwxyz0123456789";
const _profile = "9f1c2d3e-0000-4000-8000-fictic1o0000";
const _email = "pessoa@ficticio.test";
const _secret = "SEGREDO-FICTICIO-DA-CONTA";

type Scenario = {
  account?: string;
  rows?: unknown[] | null;
  queryError?: unknown;
  oauth?: () => Response;
  send?: () => Promise<Response>;
};

/// Roda um envio com tudo falso e devolve o que foi para o console.
async function logsOf(scenario: Scenario): Promise<string> {
  const pem = await fakePem();
  const lines: string[] = [];
  const methods = ["log", "error", "warn", "info", "debug"] as const;
  const real = methods.map((m) => console[m]);
  for (const m of methods) {
    console[m] = (...args: unknown[]) => {
      lines.push(args.map((x) => typeof x === "string" ? x : Deno.inspect(x)).join(" "));
    };
  }
  const realFetch = globalThis.fetch;
  const before = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
  globalThis.fetch = ((url: string) => {
    if (url.includes("oauth2")) {
      return Promise.resolve(
        scenario.oauth?.() ?? Response.json({ access_token: "ficticio" }),
      );
    }
    return scenario.send?.() ?? Promise.resolve(Response.json({}));
  }) as typeof fetch;
  const client = {
    from: () => ({
      select: () => ({
        eq: () =>
          Promise.resolve({
            data: scenario.rows === undefined
              ? [{ token: _token, platform: "android", push_format: 2 }]
              : scenario.rows,
            error: scenario.queryError ?? null,
          }),
      }),
    }),
  } as unknown as Parameters<typeof sendPushToUser>[0];
  try {
    Deno.env.set(
      "FIREBASE_SERVICE_ACCOUNT",
      scenario.account ??
        JSON.stringify({ project_id: "p", client_email: _email, private_key: pem }),
    );
    await sendPushToUser(client, _profile, note);
  } finally {
    methods.forEach((m, i) => console[m] = real[i]);
    globalThis.fetch = realFetch;
    before === undefined
      ? Deno.env.delete("FIREBASE_SERVICE_ACCOUNT")
      : Deno.env.set("FIREBASE_SERVICE_ACCOUNT", before);
  }
  return lines.join("\n");
}

/// Um erro que repete tudo o que não pode ir para o log.
const _leaky = `falha ${_token} ${_profile} ${_email} ${_secret}`;

const scenarios: [string, Scenario, string[]][] = [
  ["envio certo", {}, ["total=1 sent=1 failed=0"]],
  ["sem aparelho", { rows: [] }, ["total=0"]],
  [
    "recusa do FCM",
    {
      send: () =>
        Promise.resolve(Response.json(
          {
            error: {
              status: "NOT_FOUND",
              message: _leaky,
              details: [{ errorCode: "UNREGISTERED", token: _token }],
            },
          },
          { status: 404 },
        )),
    },
    ["platform=android code=404 UNREGISTERED", "total=1 sent=0 failed=1"],
  ],
  [
    "recusa sem JSON",
    { send: () => Promise.resolve(new Response(_leaky, { status: 500 })) },
    ["platform=android code=500 desconhecido"],
  ],
  [
    "código que não é código",
    {
      send: () =>
        Promise.resolve(Response.json({ error: { status: _leaky } }, { status: 400 })),
    },
    ["code=400 desconhecido"],
  ],
  [
    "rede falha",
    { send: () => Promise.reject(new TypeError(_leaky)) },
    ["send failed platform=android type=TypeError", "total=1 sent=0 failed=1"],
  ],
  [
    "OAuth recusa",
    {
      oauth: () =>
        Response.json({ error: "invalid_grant", error_description: _leaky }, { status: 400 }),
    },
    ["OAuth failed status=400 code=invalid_grant"],
  ],
  [
    "consulta falha",
    { rows: null, queryError: { code: "22P02", message: _leaky, details: _leaky } },
    ["failed to query device_tokens code=22P02"],
  ],
  [
    "conta de serviço ilegível",
    { account: _secret },
    ["failed to parse FIREBASE_SERVICE_ACCOUNT type=SyntaxError"],
  ],
];

for (const [name, scenario, expected] of scenarios) {
  Deno.test(`log sem token, id, e-mail nem segredo: ${name}`, async () => {
    const logs = await logsOf(scenario);
    // Nem um pedaço: o começo já bastaria para reconhecer.
    for (const value of [_token, _profile, _email, _secret]) {
      assertEquals(logs.includes(value.slice(0, 8)), false, `vazou ${value}:\n${logs}`);
    }
    for (const part of expected) {
      assertEquals(logs.includes(part), true, `faltou "${part}":\n${logs}`);
    }
  });
}
