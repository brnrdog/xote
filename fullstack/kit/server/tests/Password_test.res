open Testing.Test

test("a password matches its own hash only", () => {
  let hash = Password.hash("demo")
  equal(Password.matches("demo", Some(hash)), true)
  equal(Password.matches("Demo", Some(hash)), false)
  equal(Password.matches("demo", None), false)
  equal(Password.hash("demo") == hash, false)
})
