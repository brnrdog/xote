/***
Keeping passwords. Only what `hash` gives is stored: it has a salt of its own,
and the password cannot be read back from it. Both functions take a while, on
purpose, and the whole process waits.
*/

type buffer
@module("node:crypto") external randomBytes: int => buffer = "randomBytes"
@send external hex: (buffer, @as("hex") _) => string = "toString"
@val @scope("Buffer") external ofHex: (string, @as("hex") _) => buffer = "from"
@module("node:crypto") external scryptSync: (string, buffer, int) => buffer = "scryptSync"
@module("node:crypto") external timingSafeEqual: (buffer, buffer) => bool = "timingSafeEqual"

let hash = password => {
  let salt = randomBytes(16)
  `${hex(salt)}:${scryptSync(password, salt, 32)->hex}`
}

/** Give `None` when there is no such person. That takes as long as a wrong
    password, so that nobody learns from the time who has an account. */
let matches = (password, hashed) =>
  switch hashed->Option.map(hashed => hashed->String.split(":")) {
  | Some([salt, expected]) =>
    timingSafeEqual(scryptSync(password, ofHex(salt), 32), ofHex(expected))
  | Some(_) => JsError.throwWithMessage("A stored password hash was not made by Password.hash.")
  | None =>
    let _ = hash(password)
    false
  }
