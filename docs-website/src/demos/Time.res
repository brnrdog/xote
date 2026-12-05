// Formatting for the landing page's stopwatch example. The code sample shown
// on the page uses this module without showing it.

let pad = (n: int) => n < 10 ? `0${Int.toString(n)}` : Int.toString(n)

// Milliseconds as minutes:seconds.hundredths, like 01:07.42.
let format = (ms: int) => `${pad(ms / 60000)}:${pad(mod(ms / 1000, 60))}.${pad(mod(ms / 10, 100))}`
