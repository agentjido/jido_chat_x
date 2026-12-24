# Jido Chat V3 validation: X

Date: 2026-11-16 (America/Chicago).

## Scope

The X V3 line is validated against Jido Chat core commit
`c0e1cf36`, the last core commit before core absorbed this adapter. The core
`Chat ecosystem tests` workflow tests this package against the same commit.
The core uses consolidated Jido V3. This is offline integration evidence. It is
not Hex publication or live provider evidence.

The adapter keeps these V3 boundaries:

- one stateless `Jido.Chat.Adapter`;
- strict native or unsupported capability values;
- typed core request, result, and inbound Signals;
- an XDK client in local `Client.config`;
- no process, listener, storage, or room ownership in the adapter;
- managed Room and provider runtime ownership in Jido Chat core.

## Current migration changes

- Selected Jido Chat in `chat_dependency/0`: a local checkout from
  `JIDO_CHAT_PATH`, core commit `c0e1cf36` in dev and test, and the
  `~> 3.0.0-dev` Hex requirement in prod, so CI and the Hex package build both
  resolve it.
- Added the `fetch_participant_messages/2` Transport callback. Custom transports
  must implement it to read user-id room history.
- Removed the stale Jido Chat lock entry and selected the consolidated Jido V3
  commit required by the local core.
- Replaced the removed client option helper with explicit Client config and
  per-call options.
- Kept XDK query options behind a small allowlist and translated Chat cursors
  and limits at the transport boundary.
- Made message-page and normalization list construction linear.
- Removed an avoidable entry-point and adapter dependency cycle.
- Added explicit contract and coverage gates and focused offline tests.
- Replaced stale binding, source-pin, fallback-capability, and separate
  Messaging runtime documentation with the current Jido Chat V3 contract.

## Offline evidence

Normal tests use fixed transports and make no X network request. Live tests
keep the `:live` tag and remain excluded by default.

The current result is 15 offline tests passed and two live tests excluded. The
Adapter Test Kit gate passes 12 tests. Built-in coverage is 96.05%. Quality,
strict Credo, HTML and Markdown documentation, production compile, unused
dependency, dependency-tree, retired-reference, diff, and design-review checks
pass. The final xref graph has 6 files, 5 runtime edges, no compile edges, and
no cycles.

## Dependency boundary

```text
jido_chat_x
└── jido_chat (github: agentjido/jido_chat, ref: c0e1cf36)
    └── jido (consolidated V3 source selected by Jido Chat)
```

The adapter lock pins that Jido Chat commit for dev and test. Package
publication needs Jido Chat V3 on Hex to satisfy the prod requirement, and must
repeat the same gates.

## Live evidence

No live or paid provider call ran. X credentials, permissions, remote delivery,
webhooks, and external service behavior are not verified by this local unit.
