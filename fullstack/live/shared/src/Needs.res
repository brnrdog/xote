type t<'a> = {
  questions: array<Answers.question>,
  read: Answers.t => result<'a, Denied.t>,
}

let none = {questions: [], read: _ => Ok()}

let fault = message => {
  Console.error(message)
  Error(Denied.Failed("this browser"))
}

let ask = (query: Query.t<'input, 'output>, input) => {
  let question: Answers.question = {query: query.name, input: query.input.encode(input)}
  {
    questions: [question],
    read: answers =>
      switch answers->Answers.find(question) {
      | None => fault(`The server sent no answer for "${query.name}".`)
      | Some(Error(denied)) => Error(denied)
      | Some(Ok(json)) =>
        switch query.output.decode(json) {
        | Some(value) => Ok(value)
        | None =>
          fault(
            `The answer to "${query.name}" does not decode with its output codec. Look for a codec from Codec.make whose halves differ. It was: ${JSON.stringify(
                json,
              )}`,
          )
        }
      },
  }
}

let both = (first, second) => {
  let isNew = (question: Answers.question) =>
    !(first.questions->Array.some(asked => asked == question))
  {
    questions: Array.concat(first.questions, second.questions->Array.filter(isNew)),
    read: answers =>
      switch (first.read(answers), second.read(answers)) {
      | (Ok(a), Ok(b)) => Ok((a, b))
      | (Error(denied), _) | (_, Error(denied)) => Error(denied)
      },
  }
}

let map = (needs, fn) => {
  questions: needs.questions,
  read: answers => needs.read(answers)->Result.map(fn),
}
