// Formatting for the landing page's bill-splitting example. The code sample
// shown on the page uses this module without showing it.

let format = (amount: float) => `$${Float.toFixed(amount, ~digits=2)}`
