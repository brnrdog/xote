type part = {node: View.node, answered: Answers.t => result<Page.write, Denied.t>}
type opened = {title: unit => string, parts: array<part>}

type t = {
  questions: array<Answers.question>,
  open_: (Answers.t, Connection.t) => result<opened, Denied.t>,
}

let part = (needs: Needs.t<'data>, data, connection, view) => {
  let page = Page.make(data, connection)
  let part = {
    node: View.LazyComponent(() => view(page)),
    answered: answers => needs.read(answers)->Result.map(data => page->Page.answered(data)),
  }
  (page, part)
}

let make = (~title, ~needs: Needs.t<'data>, ~view) => {
  questions: needs.questions,
  open_: (answers, connection) =>
    needs.read(answers)->Result.map(data => {
      let (page, part) = part(needs, data, connection, view)
      {title: () => title(Signal.peek(page.data)), parts: [part]}
    }),
}

let frame = (inner, ~needs: Needs.t<'data>, ~view) => {
  let isNew = question => !(needs.questions->Array.some(asked => asked == question))
  {
    questions: Array.concat(needs.questions, inner.questions->Array.filter(isNew)),
    open_: (answers, connection) =>
      switch (needs.read(answers), inner.open_(answers, connection)) {
      | (Error(denied), _) | (_, Error(denied)) => Error(denied)
      | (Ok(data), Ok({title, parts})) =>
        let content = View.fragment(parts->Array.slice(~start=0, ~end=1)->Array.map(part => part.node))
        let (_, part) = part(needs, data, connection, page => view(page, content))
        Ok({title, parts: [part, ...parts]})
      },
  }
}

let title = opened => opened.title()

let node = opened =>
  switch opened.parts[0] {
  | Some(outermost) => outermost.node
  | None => View.null()
  }

let show = (opened, answers) => {
  let writes = opened.parts->Array.map(part => part.answered(answers))
  switch writes->Array.findMap(write =>
    switch write {
    | Error(denied) => Some(denied)
    | Ok(_) => None
    }
  ) {
  | Some(denied) => Error(denied)
  | None =>
    Page.commit(
      writes->Array.filterMap(write =>
        switch write {
        | Ok(write) => Some(write)
        | Error(_) => None
        }
      ),
    )
    Ok()
  }
}
