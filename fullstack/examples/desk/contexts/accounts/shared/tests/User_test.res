open Testing.Test

let ada: User.t = {id: "ada", name: "Ada", role: Agent}

test("a user survives the trip", () =>
  roundTrip(
    ~encode=UserCodec.user.encode,
    ~decode=UserCodec.user.decode,
    [ada, {...ada, role: Customer}],
  )
)
