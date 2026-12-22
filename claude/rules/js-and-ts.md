---
paths: **/*.ts, **/*.js, **/*.tsx, **/*.jsx
---

# JavaScript (JS) and TypeScript (TS) rules

- JS/TS modules should have only a single export
  - that export should have the same name (including casing) as the file
    - example a: `buildModule.ts` would export a `buildModule` function
      `export function buildModule () { ... }`
    - example b: `MyComponent.tsx` would export a `MyComponent` React component.
      `export const MyComponent …`

- a function should either return something and be *pure* or it should side-effect and return `void` or `Promise<void>`, but not both.
  - one exception would be logging, which may be an acceptable side-effect.

## Unit test conventions

**Preferences**:

- `it(...)` functions should have NO blank lines.
- put the response/result that we're `expect`ing against in a variable rather than inlining it.
  - exceptions:
    - when the value being `expect`ed is trivial or self-explanatory, inlining may be acceptable.
    - for a `.toThrow()` assertion, inline the arrow function that wraps the call: `expect(() => fn(arg)).toThrow(...)`. Use a named wrapper variable only when inlining would make `expect(` itself break onto multiple lines.
- keep the *expected* value passed to a matcher (`toThrow`, `toMatchObject`, `objectContaining`, ...) inline, even when it spans several lines, rather than hoisting it into a variable. Break it inside the matcher's parentheses.
  - e.g. `expect(() => fn()).toThrow(expect.objectContaining({ message: "..." }))`, broken across lines with one key per line when it doesn't fit.
- for a rejected promise, put the promise in a variable and assert with `await expect(promise).rejects...` rather than `try`/`catch` or `.catch(...)`.
- I have a strong preference for *no* logic inside unit tests. Keep cyclomatic complexity capped at `1` on new test code.
