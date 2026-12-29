import { handle } from "./index.ts";

Deno.test("market-sort validates responses and allows requests 11 and 51", async () => {
  const id = "11111111-1111-1111-1111-111111111111";
  const names = ["Salami", "Batterien", "Apfel", "Mineralwasser"];
  const categories = ["Obst", "Kühlregal", "Getränke"].map((name, i) => ({
    name,
    id: "private-" + i,
    description: "",
    examples: i === 1 ? "Aufschnitt" : "",
  }));
  const endpoint = "https://example.invalid/chat";
  const original = globalThis.fetch;
  let calls = 0;
  let status = 200;
  let finish_reason = "stop";
  let content = '{"assignments":[1,null,0,2]}';
  const received: string[][] = [];
  let batchResponse = false;
  let latestItems: string[] = [];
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
    const { messages } = JSON.parse(String(init?.body));
    latestItems = JSON.parse(messages[1].content).items;
    let responseContent = content;
    if (batchResponse) {
      received.push(latestItems);
      responseContent = JSON.stringify({
        assignments: latestItems.map((item) => Number(item) % 3),
      });
    }
    return Response.json(
      { choices: [{ finish_reason, message: { content: responseContent } }] },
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
  async function check(expected: unknown, status = 200, items = names) {
    const response = await handle(
      new Request(endpoint, {
        method: "POST",
        headers: { Authorization: "Bearer test" },
        body: JSON.stringify({
          names: items,
          listId: id,
          marketId: id,
          revision: 1,
        }),
      }),
    );
    if (
      response.status !== status ||
      await response.text() !== JSON.stringify(expected)
    ) {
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
    await check({ error: "invalid" }, 502);
    finish_reason = "length";
    await check({ error: "invalid" }, 502);
    finish_reason = "stop";
    for (content of ["{", '{"assignments":[0]}']) {
      await check({ error: "invalid" }, 502);
    }
    for (
      const [code, error, expectedStatus] of [
        [429, "budget", 429],
        [401, "provider_auth", 502],
        [0, "timeout", 504],
        [400, "provider_request", 502],
        [503, "market_sort_unavailable", 503],
      ] as const
    ) {
      status = code;
      await check({ error }, expectedStatus);
    }

    status = 200;
    batchResponse = true;
    const longList = Array.from({ length: 81 }, (_, index) => String(index));
    await check(
      {
        assignments: longList.map((item) => "private-" + Number(item) % 3),
      },
      200,
      longList,
    );
    if (
      JSON.stringify(received.map((batch) => batch.length)) !==
        "[20,20,20,20,1]" ||
      JSON.stringify(received.flat()) !== JSON.stringify(longList)
    ) {
      throw Error("Expected ordered batches to cover every name exactly once");
    }
    await check(
      { error: "market_sort_unavailable" },
      413,
      Array(161).fill("a"),
    );

    batchResponse = false;
    categories[0].examples = "Äpfel, Apfel";
    categories[1].examples = "Salami; Apfel\nKäse";
    content = '{"assignments":[null,0]}';
    await check(
      {
        assignments: ["private-1", null, "private-0", "private-0"],
      },
      200,
      ["  SALAMI  ", "Batterien", "Apfel", "A\u0308pfel"],
    );
    if (JSON.stringify(latestItems) !== '["Batterien","Apfel"]') {
      throw Error("Only uncertain names should be sent to the model");
    }

    const before = calls;
    Deno.env.delete("MARKET_SORT_AI_KEY");
    await check(
      {
        assignments: ["private-1", "private-0"],
      },
      200,
      ["Salami", "Obst"],
    );
    if (calls !== before) throw Error("Exact matches should skip the model");
    await check({ error: "configuration" }, 503, ["Batterien"]);
  } finally {
    globalThis.fetch = original;
    for (const [key, value] of previous) {
      value === undefined ? Deno.env.delete(key) : Deno.env.set(key, value);
    }
  }
});
