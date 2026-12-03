import assert from "node:assert/strict";
import { test } from "node:test";

import { UsageError } from "../src/errors.ts";
import {
  PLACEHOLDER_TEAM,
  checkAppId,
  checkDisplayName,
  checkProjectName,
  checkTeamId,
  defaultAppId,
  displayNameFrom,
} from "../src/names.ts";

test("project names are lowercase slugs", () => {
  for (const name of ["a", "island-town", "game2", "a".repeat(50)]) {
    assert.equal(checkProjectName(name), name);
  }
  for (const name of ["", "Island", "2game", "-game", "game-", "my--game", "my_game", "a b", "a".repeat(51), "../x"]) {
    assert.throws(() => checkProjectName(name), UsageError, name);
  }
});

test("display name defaults to title case", () => {
  assert.equal(displayNameFrom("island-town"), "Island Town");
  assert.equal(displayNameFrom("x"), "X");
});

test("display names cannot break the files they are written into", () => {
  assert.equal(checkDisplayName("  Island Town  "), "Island Town");
  for (const name of ["", "   ", 'Say "hi"', "back\\slash", "two\nlines", "x".repeat(51)]) {
    assert.throws(() => checkDisplayName(name), UsageError, JSON.stringify(name));
  }
});

test("app IDs work as both a bundle ID and an Android package", () => {
  assert.equal(defaultAppId("island-town"), "com.example.islandtown");
  for (const id of ["com.example.islandtown", "dev.studio.game2", "a.b"]) {
    assert.equal(checkAppId(id), id);
  }
  for (const id of ["islandtown", "com.example.island-town", "com.example.island_town", "com.Example.game", "com.2x.game", "com..game", ".com.game", "com.game."]) {
    assert.throws(() => checkAppId(id), UsageError, id);
  }
});

test("a missing team becomes the placeholder", () => {
  assert.equal(checkTeamId(undefined), PLACEHOLDER_TEAM);
  assert.equal(checkTeamId(""), PLACEHOLDER_TEAM);
  assert.equal(checkTeamId("AB12CD34EF"), "AB12CD34EF");
  for (const team of ["ab12cd34ef", "AB12CD34E", "AB12CD34EFG", "AB12-D34EF"]) {
    assert.throws(() => checkTeamId(team), UsageError, team);
  }
});
