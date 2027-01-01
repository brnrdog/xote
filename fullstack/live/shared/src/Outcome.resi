/***
Says next to a button or form why its command did not work. The wording of
`NotDone` problems is the same in the whole app. `refused` words the context's
own errors.

```rescript
<Live.Outcome state=action.state refused=NoteText.error />
```
*/
type props<'error> = {state: Signal.t<Action.state<'error>>, refused: 'error => string}

let make: props<'error> => View.node
