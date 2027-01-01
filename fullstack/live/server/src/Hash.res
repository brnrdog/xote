/***
SHA-256 in hexadecimal digits. Internal to Xote Live.
*/

type hash
@module("node:crypto") external createHash: string => hash = "createHash"
@send external update: (hash, 'data) => hash = "update"
@send external digest: (hash, @as("hex") _) => string = "digest"

let sha256 = (text: string) => createHash("sha256")->update(text)->digest
