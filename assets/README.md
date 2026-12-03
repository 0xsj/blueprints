# Assets

Where the art comes from, and the record of what it is and what it may be
used for.

- `source/`: what an asset is made from. Each blueprint's models are made by
  a Blender script, `source/<blueprint>/build_models.py`, from the shapes in
  `source/lowpoly.py`; run `make models` to rebuild them all.
- `manifests/`: one file per set of assets, saying where it came from, who
  owns it, its licence and where its files live.

Exported files live with whatever uses them: models in a blueprint's `art/`
directory, the typeface in the `ui` addon. Binary files are stored with Git
LFS; the patterns are in `.gitattributes`.

Every asset needs a manifest before it is added, and nothing is added without
a licence that allows it to be shipped in a game.
