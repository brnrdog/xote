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

let matches = (password, hashed) =>
  switch hashed->String.split(":") {
  | [salt, expected] => timingSafeEqual(scryptSync(password, ofHex(salt), 32), ofHex(expected))
  | _ => false
  }
