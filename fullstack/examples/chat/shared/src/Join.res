/* A plain HTML form, answered by the server's `People.join`. */

@xote.component
let make = (~failed: bool) =>
  <main class="join">
    <h1> {"Join the chat"} </h1>
    <form method="post" action="/join">
      <label for_="name"> {"Your name"} </label>
      <input
        id="name" name="name" required=true maxLength=Message.longestName autoComplete="nickname"
      />
      <p class="outcome" role="alert">
        {failed ? `A name has 1 to ${Int.toString(Message.longestName)} characters.` : ""}
      </p>
      <button type_="submit"> {"Join"} </button>
    </form>
    <p class="quiet"> {"There is no password: anybody can use any name."} </p>
  </main>

let screen = (~failed) =>
  Live.Screen.make(~title=_ => "Join", ~needs=Live.Needs.none, ~view=_ => make({failed: failed}))
