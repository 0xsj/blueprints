/** A problem with what the user asked for. The CLI prints it and exits 2. */
export class UsageError extends Error {
  override name = "UsageError";
}

/** A problem with the source repository. The CLI prints it and exits 1. */
export class SourceError extends Error {
  override name = "SourceError";
}
