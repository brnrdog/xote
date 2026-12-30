/***
Keeps the identity of data that did not change. Internal to the kit.
*/

/** `next`, with every part that equals a part of `previous` replaced by it. */
let equalParts: ('a, 'a) => 'a
