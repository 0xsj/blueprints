# Contracts

`behavior/<id>.md` states what an addon or blueprint promises: admitted
inputs, defaults, limits and what is explicitly not provided. Code and tests
follow the contract; change the contract first when behavior changes.

Fixtures live beside the tests that read them, inside each addon, so they are
available at `res://` paths in every project.
