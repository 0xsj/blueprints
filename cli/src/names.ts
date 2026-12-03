import { UsageError } from "./errors.ts";

export const PLACEHOLDER_TEAM = "REPLACE_TEAM_ID";

const NAME_PATTERN = /^[a-z][a-z0-9-]{0,49}$/;
// Letters and digits only in each segment: Android refuses hyphens and iOS
// refuses underscores, so neither is allowed.
const APP_ID_PATTERN = /^[a-z][a-z0-9]*(\.[a-z][a-z0-9]*)+$/;
const TEAM_PATTERN = /^[A-Z0-9]{10}$/;
const DISPLAY_FORBIDDEN = /["\\\n\r\t]/;

/** The directory and project name: a lowercase slug of up to 50 characters. */
export function checkProjectName(name: string): string {
  if (!NAME_PATTERN.test(name) || name.endsWith("-") || name.includes("--")) {
    throw new UsageError(
      `'${name}' is not a usable project name. Use 1 to 50 lowercase letters, digits and ` +
        "single hyphens, starting with a letter.",
    );
  }
  return name;
}

/** "island-town" becomes "Island Town". */
export function displayNameFrom(name: string): string {
  return name
    .split("-")
    .map((word) => word.charAt(0).toUpperCase() + word.slice(1))
    .join(" ");
}

export function checkDisplayName(displayName: string): string {
  const trimmed = displayName.trim();
  if (trimmed.length === 0 || trimmed.length > 50 || DISPLAY_FORBIDDEN.test(trimmed)) {
    throw new UsageError(
      "The display name must be 1 to 50 characters without quotes, backslashes or line breaks.",
    );
  }
  return trimmed;
}

/** "island-town" becomes "com.example.islandtown". */
export function defaultAppId(name: string): string {
  return `com.example.${name.replaceAll("-", "")}`;
}

/** One identifier used as both the iOS bundle ID and the Android package. */
export function checkAppId(appId: string): string {
  if (!APP_ID_PATTERN.test(appId) || appId.length > 100) {
    throw new UsageError(
      `'${appId}' is not a usable app ID. Use at least two dot-separated parts of lowercase ` +
        "letters and digits, each starting with a letter, such as com.example.islandtown.",
    );
  }
  return appId;
}

/** An Apple team ID, or the placeholder when none is given. */
export function checkTeamId(team: string | undefined): string {
  if (team === undefined || team === "") return PLACEHOLDER_TEAM;
  if (!TEAM_PATTERN.test(team)) {
    throw new UsageError(
      `'${team}' is not an Apple team ID. It is 10 capital letters and digits.`,
    );
  }
  return team;
}
