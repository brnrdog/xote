/* Decoded answers are always new objects, and Xote compares by identity. This
   returns `next` with every part that equals a part of `previous` replaced by
   the old object, so a list row whose item did not change stays as it is. Items
   of an array are matched by content, since a new one can shift the rest. Plain
   data only: what came out of a codec, or was made from that. */
let equalParts: ('a, 'a) => 'a = %raw(`function (previous, next) {
  const isObject = value => typeof value === "object" && value !== null
  const reuse = (before, after) => {
    if (before === after || !isObject(before) || !isObject(after)) return after
    if (Array.isArray(before) !== Array.isArray(after)) return after
    if (Array.isArray(after)) {
      const known = new Map(before.map(item => [JSON.stringify(item), item]))
      const items = after.map((item, index) => {
        const text = JSON.stringify(item)
        return known.has(text) ? known.get(text) : reuse(before[index], item)
      })
      const same = items.length === before.length && items.every((item, i) => item === before[i])
      return same ? before : items
    }
    const keys = Object.keys(after)
    const result = {}
    let same = keys.length === Object.keys(before).length
    for (const key of keys) {
      result[key] = reuse(before[key], after[key])
      if (!(key in before) || result[key] !== before[key]) same = false
    }
    return same ? before : result
  }
  return reuse(previous, next)
}`)
