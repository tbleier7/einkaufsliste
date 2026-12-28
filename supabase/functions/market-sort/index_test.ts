import { handle } from "./index.ts";

Deno.test("market-sort validates responses and allows requests 11 and 51", async () => {
  const id = "11111111-1111-1111-1111-111111111111";
  const names = ["Salami", "Batterien", "Apfel", "Mineralwasser"];
  const categories = ["Obst", "Kühlregal", "Getränke"].map((name, i) => ({
    name,
    id: "private-" + i,
    description: "",
    examples: i === 1 ? "Salami" : "",
  }));
  const endpoint = "https://example.invalid/chat";
  const original = globalThis.fetch;
  let calls = 0;
  let status = 200;
  let finish_reason = "stop";
  let content = '{"assignments":[1,null,0,2]}';
  globalThis.fetch = async (input, init) => {
    const url = String(input);
    if (url.endsWith("/auth/v1/user")) return Response.json({});
    if (url.includes("/shopping_lists?")) return Response.json([{ id }]);
    if (url.includes("/market_catalog_markets?")) {
      return Response.json([{ revision: 1, categories }]);
    }
    if (
      url !== endpoint || String(init?.body).includes("private-") ||
      String(init?.body).includes(id)
    ) throw Error("Unexpected request");
    calls++;
    if (status === 0) throw new DOMException("", "TimeoutError");
    return Response.json(
      { choices: [{ finish_reason, message: { content } }] },
      { status },
    );
  };
  const env = {
    SUPABASE_URL: "https://example.invalid",
    SUPABASE_ANON_KEY: "test",
    MARKET_SORT_AI_MODEL: "model",
    MARKET_SORT_AI_URL: endpoint,
    MARKET_SORT_AI_KEY: "test",
  };
  const previous = new Map(
    Object.keys(env).map((key) => [key, Deno.env.get(key)]),
  );
  async function check(expected: unknown) {
    const response = await handle(
      new Request(endpoint, {
        method: "POST",
        headers: { Authorization: "Bearer test" },
        body: JSON.stringify({ names, listId: id, marketId: id, revision: 1 }),
      }),
    );
    if (await response.text() !== JSON.stringify(expected)) {
      throw Error("Unexpected result at call " + calls);
    }
  }
  try {
    for (const [key, value] of Object.entries(env)) Deno.env.set(key, value);
    for (let i = 1; i <= 51; i++) {
      await check({
        assignments: ["private-1", null, "private-0", "private-2"],
      });
      if (calls !== i) throw Error("Expected one request per sort");
    }
    content = '{"assignments":[-1,3,"0",1]}';
    await check({ assignments: [null, null, null, "private-1"] });
    finish_reason = "length";
    await check({ error: "invalid" });
    finish_reason = "stop";
    for (content of ["{", '{"assignments":[0]}']) {
      await check({ error: "invalid" });
    }
    for (
      const [code, error] of [[429, "budget"], [401, "provider_auth"], [
        0,
        "timeout",
      ], [503, "market_sort_unavailable"]] as const
    ) {
      status = code;
      await check({ error });
    }
  } finally {
    globalThis.fetch = original;
    for (const [key, value] of previous) {
      value === undefined ? Deno.env.delete(key) : Deno.env.set(key, value);
    }
  }
});
