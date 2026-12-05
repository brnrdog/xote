// The players behind the landing page's leaderboard example. The code sample
// shown on the page uses this module without showing it.

type player = {name: string, score: Signal.t<int>}

let player = (name, score) => {name, score: Signal.make(score)}

let all = [player("Mika", 18), player("Jo", 14), player("Sam", 11), player("Ren", 7), player("Ola", 4)]
