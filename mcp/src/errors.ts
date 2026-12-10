/** A tool failure with a stable code and a hint for the next action. */
export class ToolError extends Error {
  constructor(
    readonly code: string,
    message: string,
    readonly hint = "",
  ) {
    super(message);
  }
}

export function errorText(code: string, message: string, hint = ""): string {
  return `Error ${code}: ${message}` + (hint ? `\nHint: ${hint}` : "");
}
