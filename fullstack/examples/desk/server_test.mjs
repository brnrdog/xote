/* The whole server in this process, with storage in memory and no socket. */
import assert from "node:assert/strict";
import { test } from "node:test";
import * as Wiring from "./server/src/Wiring.res.mjs";
import * as Seed from "./server/src/Seed.res.mjs";
import * as AccountsStore from "./contexts/accounts/server/src/AccountsStore.res.mjs";
import * as Server from "../../live/server/src/Server.res.mjs";
import * as Session from "../../live/server/src/Session.res.mjs";
import * as TicketStore from "./contexts/ticketing/server/src/TicketStore.res.mjs";
import * as Ticket from "./contexts/ticketing/shared/src/Ticket.res.mjs";
import * as TicketCodec from "./contexts/ticketing/shared/src/TicketCodec.res.mjs";

const origin = "http://desk.test";
const slowly = (store) =>
  Object.fromEntries(
    Object.entries(store).map(([name, fn]) => [
      name,
      async (...args) => {
        await new Promise((resolve) => setTimeout(resolve, Math.random() * 5));
        return fn(...args);
      },
    ]),
  );

const start = async ({ wrap = (store) => store } = {}) => {
  const log = [];
  const accountsStore = AccountsStore.memory();
  const ticketStore = TicketStore.memory();
  await Seed.fill(accountsStore, ticketStore);
  const handle = Server.make({
    ...Wiring.config(wrap(accountsStore), wrap(Session.memory()), wrap(ticketStore)),
    log: (reference, details) => log.push({ reference, details }),
  });
  const get = (path, cookie = "") => handle(new Request(origin + path, { headers: { cookie } }));
  const post = (path, body, { cookie = "", from = origin } = {}) =>
    handle(new Request(origin + path, { method: "POST", body, headers: { cookie, origin: from } }));
  const signIn = async (email) => {
    const response = await post("/sign-in", new URLSearchParams({ email, password: "demo", next: "/tickets" }).toString());
    assert.equal(response.headers.get("location"), "/tickets");
    return response.headers.get("set-cookie").split(";")[0];
  };
  const stampOf = async (cookie) =>
    JSON.parse((await (await get("/tickets", cookie)).text()).match(/id="page-data">(.*?)<\/script>/)[1]).stamp;
  const command = async (cookie, ticketId, action, options = {}) => {
    const body = JSON.stringify({
      stamp: options.stamp ?? (await stampOf(cookie)),
      context: options.context ?? "ticketing",
      command: { ticketId, action },
      questions: options.questions ?? [{ query: "ticketing.ticket", input: ticketId }],
    });
    const response = await post("/_command", body, { cookie, ...options });
    const text = await response.text();
    const reply = { status: response.status, ...(text.startsWith("{") ? JSON.parse(text) : { text }) };
    /* So that a test that did not expect it shows the reason, not only a reference. */
    if (reply.result?.why?.reference) reply.result.log = log.find(({ reference }) => reference === reply.result.why.reference)?.details;
    return reply;
  };
  return { handle, get, post, signIn, stampOf, command, log, ticketStore };
};

const people = [
  ["ada@desk.test", "Ada"],
  ["grace@desk.test", "Grace"],
  ["carl@example.test", "Carl"],
  ["dora@example.test", "Dora"],
];

test("400 page loads at once show each person only their own data", async () => {
  const { get, signIn } = await start({ wrap: slowly });
  const cookies = await Promise.all(people.map(([email]) => signIn(email)));
  await Promise.all(
    Array.from({ length: 400 }, async (_, i) => {
      const who = i % 4;
      const html = await (await get(i % 3 ? "/tickets" : "/tickets?status=open", cookies[who])).text();
      assert.match(html, new RegExp(`class="who">(<!--.*?-->)?${people[who][1]} \\(`));
      if (who === 2) assert.doesNotMatch(html, /Dora|Hill Road|Wrong address/);
      if (who === 3) assert.doesNotMatch(html, /Carl|Cannot print/);
      if (who < 2) assert.match(html, /Cannot print[^]*|Wrong address/);
      if (i % 3 === 0) assert.doesNotMatch(html, /Thanks!/);
    }),
  );
});

test("the rules hold for commands sent by hand", async () => {
  const { signIn, command, ticketStore } = await start();
  const carl = await signIn("carl@example.test");
  const assign = { type: "assign", agentId: "ada" };
  assert.deepEqual((await command(carl, "t1", assign)).result, { type: "refused", error: "agentsOnly" });
  assert.deepEqual((await command(carl, "t2", assign)).result, { type: "refused", error: "noSuchTicket" });
  const foreign = await command(carl, "t2", "close");
  assert.deepEqual(foreign.result, { type: "refused", error: "noSuchTicket" });
  assert.deepEqual(Object.values(foreign.answered.answers), [{ type: "denied", why: "notFound" }]);
  assert.equal((await ticketStore.find("t2")).status, "Open");

  const ada = await signIn("ada@desk.test");
  const done = await command(ada, "t1", assign);
  assert.equal(done.result, "done");
  const [{ value }] = Object.values(done.answered.answers);
  assert.equal(value.assignee.name, "Ada");
});

test("only an agent changes a priority, and only to one there is", async () => {
  const { signIn, command, get, ticketStore } = await start();
  const carl = await signIn("carl@example.test");
  const ada = await signIn("ada@desk.test");
  const low = { type: "setPriority", priority: "low" };
  assert.deepEqual((await command(carl, "t3", low)).result, { type: "refused", error: "agentsOnly" });
  assert.equal((await command(ada, "t3", { ...low, priority: "urgent" })).status, 400);
  assert.equal((await ticketStore.find("t3")).priority, "Normal");
  assert.equal((await command(ada, "t3", low)).result, "done");
  assert.deepEqual((await command(ada, "t3", low)).result, { type: "refused", error: "alreadyThatPriority" });
  assert.match(await (await get("/tickets?priority=low", carl)).text(), /Password reset/);
  assert.doesNotMatch(await (await get("/tickets?priority=high", carl)).text(), /Password reset/);
  /* An address with a priority there is not shows them all, as with a status. */
  assert.match(await (await get("/tickets?priority=urgent", carl)).text(), /Password reset/);
});

test("a customer opens a ticket once, however often it is sent", async () => {
  const { signIn, command, ticketStore, get } = await start();
  const carl = await signIn("carl@example.test");
  const ada = await signIn("ada@desk.test");
  const id = "0123456789abcdef0123456789abcdef";
  const draft = { subject: "Scanner", text: "Only black pages.", priority: "high" };
  const open = { type: "openNew", draft };
  assert.deepEqual((await command(ada, id, open)).result, { type: "refused", error: "customersOnly" });
  assert.deepEqual((await command(carl, "mine", open)).result, { type: "refused", error: "badId" });
  assert.deepEqual((await command(carl, id, { ...open, draft: { ...draft, subject: " " } })).result, { type: "refused", error: { type: "invalid", problems: [["subject", "Give it a subject."]] } });
  assert.equal(await ticketStore.find(id), undefined);
  assert.equal((await command(carl, id, open)).result, "done");
  assert.equal((await command(carl, id, open)).result, "done");
  assert.equal((await ticketStore.find(id)).messages.length, 1);
  assert.match(await (await get("/tickets?assignee=unassigned&status=open&q=SCANNER", ada)).text(), /Only|Scanner/);
  assert.doesNotMatch(await (await get("/tickets?assignee=me&q=scanner", ada)).text(), />Scanner</);
});

test("when nobody can tell who is asking, that is logged and answered too", async () => {
  let isBroken = false;
  const wrap = (store) => ({
    ...store,
    ...(store.find && store.remove && {
      find: async (...args) => {
        if (isBroken) throw new Error("database is locked");
        return store.find(...args);
      },
    }),
  });
  const { get, signIn, stampOf, command, log } = await start({ wrap });
  const ada = await signIn("ada@desk.test");
  const stamp = await stampOf(ada);
  isBroken = true;
  const reply = await command(ada, "t1", "close", { stamp });
  assert.equal(reply.status, 500);
  assert.equal(reply.result.why.reference, log.at(-1).reference);
  const questions = JSON.stringify([{ query: "ticketing.ticket", input: "t1" }]);
  const live = await get(`/_live?${new URLSearchParams({ stamp, questions })}`, ada);
  const reader = live.body.getReader();
  const message = new TextDecoder().decode((await reader.read()).value);
  assert.match(message, new RegExp(`"why":{"type":"failed","reference":"${log.at(-1).reference}"}`));
  assert.match(log.at(-1).details, /database is locked/);
  await reader.cancel();
});

test("a command is turned away when it is not from this site, or out of date", async () => {
  const { signIn, stampOf, command, ticketStore, log } = await start();
  const ada = await signIn("ada@desk.test");
  const grace = await signIn("grace@desk.test");
  const close = "close";
  const foreign = await command(ada, "t1", close, { from: "https://evil.test" });
  assert.equal(foreign.status, 400);
  assert.equal(foreign.result.why.reference, log.at(-1).reference);
  const own = await stampOf(ada);
  assert.deepEqual((await command(ada, "t1", close, { stamp: own.replace(/^\w+/, "0") })).result, { type: "stale", what: "build" });
  /* The page was made for Ada, and Grace has signed in since. */
  assert.deepEqual((await command(grace, "t1", close, { stamp: own })).result, { type: "stale", what: "viewer" });
  assert.deepEqual((await command("", "t1", close, { stamp: own })).result, { type: "stale", what: "viewer" });
  assert.equal((await command(ada, "t1", { type: "explode" })).status, 400);
  assert.match(log.at(-1).details, /A command of "ticketing" does not decode.*explode/);
  assert.equal((await command(ada, "t1", close, { context: "billing" })).status, 400);
  /* Names that every JavaScript object has are not names of contexts. */
  assert.equal((await command(ada, "t1", close, { context: "constructor" })).status, 400);
  assert.match(log.at(-1).details, /Nothing carries out the commands of "constructor".*: ticketing\./);
  const many = Array.from({ length: 21 }, () => ({ query: "ticketing.people", input: null }));
  assert.equal((await command(ada, "t1", close, { questions: many })).status, 400);
  assert.equal((await ticketStore.find("t1")).status, "Open");
});

test("a visitor cannot write lines of their own into the log", async () => {
  const { get, stampOf, log, command, signIn } = await start();
  const ada = await signIn("ada@desk.test");
  const name = "x\n[deadbeef] FORGED" + "x".repeat(1000);
  const questions = JSON.stringify([{ query: name, input: null }]);
  const live = await get(`/_live?${new URLSearchParams({ stamp: await stampOf(ada), questions })}`, ada);
  const reader = live.body.getReader();
  await reader.read();
  await reader.cancel();
  await command(ada, "t1", "close", { context: name });
  await command(ada, "t1", { type: name });
  assert.equal(log.length, 3);
  for (const { details } of log) {
    assert.match(details, /FORGED/);
    assert.doesNotMatch(details, /^\[deadbeef\]/m);
    assert.ok(details.length < 600);
  }
});

test("a visitor is sent to sign in, and gets no answers from the stream", async () => {
  const { get, stampOf, post } = await start();
  const page = await get("/tickets/t1");
  assert.equal(page.status, 303);
  assert.equal(page.headers.get("location"), "/sign-in?next=%2Ftickets%2Ft1");
  const stamp = JSON.parse((await (await get("/sign-in")).text()).match(/id="page-data">(.*?)<\/script>/)[1]).stamp;
  const questions = JSON.stringify([{ query: "ticketing.ticket", input: "t1" }]);
  const live = await get(`/_live?${new URLSearchParams({ stamp, questions })}`);
  const reader = live.body.getReader();
  assert.match(new TextDecoder().decode((await reader.read()).value), /"why":"notSignedIn"/);
  await reader.cancel();
  const wrong = await post("/sign-in", "email=ada@desk.test&password=no&next=//evil.test");
  assert.equal(wrong.headers.get("location"), "/sign-in?failed=1&next=%2F");
  assert.equal(wrong.headers.get("set-cookie"), null);
});

test("a stream answers at once, after a change, and ends when its person signs out", async () => {
  const { get, post, signIn, stampOf, command } = await start();
  const ada = await signIn("ada@desk.test");
  const carl = await signIn("carl@example.test");
  const questions = JSON.stringify([{ query: "ticketing.ticket", input: "t1" }]);
  const live = await get(`/_live?${new URLSearchParams({ stamp: await stampOf(carl), questions })}`, carl);
  assert.equal(live.headers.get("content-type"), "text/event-stream");
  const reader = live.body.getReader();
  const next = async () => new TextDecoder().decode((await reader.read()).value);
  assert.match(await next(), /^event: answers\ndata: .*"assignee":null/);
  await command(ada, "t1", { type: "assign", agentId: "grace" });
  assert.match(await next(), /"assignee":\{"id":"grace"/);
  await post("/sign-out", "", { cookie: carl });
  assert.equal(await next(), 'event: stale\ndata: "viewer"\n\n');
  assert.equal((await reader.read()).done, true);
});

test("signing in and out is for this site's own pages, and ends the old session", async () => {
  const { get, post, signIn } = await start();
  const evil = "https://evil.test";
  const form = "email=ada@desk.test&password=demo&next=/tickets";
  const refused = await post("/sign-in", form, { from: evil });
  assert.equal(refused.status, 403);
  assert.equal(refused.headers.get("set-cookie"), null);

  const ada = await signIn("ada@desk.test");
  assert.equal((await post("/sign-out", "", { cookie: ada, from: evil })).status, 403);
  assert.equal((await get("/tickets", ada)).status, 200);
  await post("/sign-in", form, { cookie: ada });
  assert.equal((await get("/tickets", ada)).status, 303);
});

test("a fault while signing in is logged and gives a reference", async () => {
  const broken = (store) => ({ ...store, accountByEmail: async () => { throw new Error("database is locked"); } });
  const { post, log } = await start({ wrap: broken });
  const response = await post("/sign-in", "email=ada@desk.test&password=demo");
  assert.equal(response.status, 500);
  assert.match(log[0].details, /database is locked/);
  assert.equal(await response.text(), `Something went wrong. Reference: ${log[0].reference}`);
});

test("addresses that show nothing have a status that says so", async () => {
  const { get, handle, signIn, log } = await start();
  const ada = await signIn("ada@desk.test");
  for (const [path, status] of [["/nope", 404], ["/favicon.ico", 404], ["/tickets/none", 404], ["/%", 400], ["/tickets", 200]])
    assert.equal((await get(path, ada)).status, status, path);
  assert.match(await (await get("/nope", ada)).text(), /Not found/);
  assert.equal((await handle(new Request(`${origin}/sign-in`, { method: "HEAD" }))).status, 200);
  assert.deepEqual(log, []);
  assert.equal((await get("/_live?questions=nonsense", ada)).status, 400);
  assert.match(log[0].details, /A stream needs a stamp/);
});

test("every question that a screen of the app asks has an answer", async () => {
  const { get, signIn, log } = await start();
  const cookies = [await signIn("ada@desk.test"), await signIn("carl@example.test")];
  for (const path of ["/", "/tickets", "/tickets?status=open&priority=high&assignee=me&q=a", "/tickets/new", "/tickets/t1", "/sign-in"])
    for (const cookie of cookies) assert.equal((await get(path, cookie)).status, 200, `${path}: ${log.at(-1)?.details}`);
  assert.deepEqual(log, []);
});

test("a customer is told of no agents", async () => {
  const { command, signIn } = await start();
  const peopleFor = async (email) => {
    const cookie = await signIn(email);
    const questions = [{ query: "ticketing.people", input: null }];
    const { answered } = await command(cookie, "t1", { type: "reply", text: "" }, { questions });
    return Object.values(answered.answers)[0].value;
  };
  assert.deepEqual((await peopleFor("carl@example.test")).agents, []);
  assert.deepEqual((await peopleFor("ada@desk.test")).agents.map(({ name }) => name), ["Ada", "Grace"]);
});

test("a stored token is the whole hash", async () => {
  let stored;
  const wrap = (store) => ({
    ...store,
    ...(store.remove && { add: (session, now) => ((stored = session.tokenHash), store.add(session, now)) }),
  });
  const { signIn } = await start({ wrap });
  await signIn("ada@desk.test");
  assert.match(stored, /^[0-9a-f]{64}$/);
});

/* The streams ask the same questions, so an answer shared between them, or a
   person kept anywhere but in the request, shows up as somebody else's data. */
test("streams and replies of several people, all at once, never mix", async () => {
  const { get, signIn, stampOf, command, log } = await start({ wrap: slowly });
  const cookies = await Promise.all(people.map(([email]) => signIn(email)));
  const stamps = await Promise.all(cookies.map(stampOf));
  const questions = [
    { query: "accounts.me", input: null },
    { query: "ticketing.tickets", input: TicketCodec.filter.encode(Ticket.everything) },
  ];
  let checked = 0;
  const check = ({ answers }, who) => {
    const [me, tickets] = questions.map(({ query }) => {
      const found = Object.entries(answers).find(([key]) => key.startsWith(query))[1];
      assert.ok(found.type === "answer", `${query}: ${JSON.stringify(found)}. The log: ${log.at(-1)?.details}`);
      return found.value;
    });
    const name = people[who][1];
    assert.equal(me.name, name);
    const customers = new Set(tickets.map(({ customer }) => customer.name));
    assert.deepEqual([...customers].sort(), who < 2 ? ["Carl", "Dora"] : [name]);
    checked++;
  };
  const streams = await Promise.all(
    Array.from({ length: 12 }, async (_, i) => {
      const who = i % 4;
      const url = `/_live?${new URLSearchParams({ stamp: stamps[who], questions: JSON.stringify(questions) })}`;
      const reader = (await get(url, cookies[who])).body.getReader();
      const read = async () => {
        for (;;) {
          const { done, value } = await reader.read();
          if (done) return;
          check(JSON.parse(new TextDecoder().decode(value).match(/^data: (.*)$/m)[1]), who);
        }
      };
      return { reader, reading: read() };
    }),
  );
  await Promise.all(
    Array.from({ length: 80 }, async (_, i) => {
      const who = i % 4;
      await new Promise((resolve) => setTimeout(resolve, Math.random() * 100));
      const { result, answered } = await command(cookies[who], who === 3 ? "t2" : "t1", { type: "reply", text: `${i}` }, { stamp: stamps[who], questions });
      assert.equal(result, "done");
      check(answered, who);
    }),
  );
  await new Promise((resolve) => setTimeout(resolve, 100));
  for (const { reader } of streams) await reader.cancel();
  await Promise.all(streams.map(({ reading }) => reading));
  /* 80 in replies, and the rest on streams. Changes that come together are sent once,
     so how many there are depends on the machine. */
  assert.ok(checked > 120, `only ${checked} sets of answers`);
});

test("the example data replaces nothing that is there", async () => {
  const accounts = AccountsStore.memory();
  const tickets = TicketStore.memory();
  await Seed.fill(AccountsStore.memory(), tickets);
  const own = { ...(await tickets.find("t1")), subject: "Mine" };
  await tickets.update("t1", () => ({ TAG: "Ok", _0: own }));
  await accounts.addAccount({ user: { id: "carl", name: "Karl", role: "Customer" }, email: "carl@example.test", passwordHash: "" });
  await Seed.fill(accounts, tickets);
  assert.equal((await tickets.find("t1")).subject, "Mine");
  assert.equal((await accounts.user("carl")).name, "Karl");
  assert.equal((await accounts.agents()).length, 2);
});
