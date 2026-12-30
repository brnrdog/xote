open Testing.Test

let ada: User.t = {id: "ada", name: "Ada", role: Agent}

test("a user survives the trip", () =>
  roundTrip(~encode=UserCodec.user.encode, ~decode=UserCodec.user.decode, [
    ada,
    {...ada, role: Customer},
  ])
)
test("the key changes with the person and with the role", () => {
  equal(User.key(Some(ada)) == User.key(Some({...ada, role: Customer})), false)
  equal(User.key(Some(ada)) == User.key(None), false)
  equal(User.key(Some(ada)), User.key(Some({...ada, name: "Ada L."})))
})
