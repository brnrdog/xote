/***
Says next to a button or form why its command did not work. The wording of
`Unsent` problems is the same in the whole app. `refused` words the context's
own errors.

```rescript
<Kit.Outcome state=action.state refused=TicketText.error />
```
*/
type props<'error> = {state: Signal.t<Action.state<'error>>, refused: 'error => string}

let make: props<'error> => View.node
