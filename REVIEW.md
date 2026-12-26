# PST implementation review

This is the implementer's second pass over the contracts, with separate static analysis, adversarial tests and a Sepolia fork rehearsal. An independent contributor still needs to review the final source and manifest before release. There was no broadcast or verification of deployed application addresses.

## Evidence

I copied the source, script, tests, configuration, ABI exports and vendored libraries into a fresh directory without scratch files, previous builds or pinned inputs. Solidity 0.8.26 compiled 45 files offline. The build, format check, both test runs, high-severity Slither pass and chain-guarded rehearsal succeeded there. Both exported ABIs matched fresh compiler output.

| Check | Result |
| --- | --- |
| Offline suite, verifier seed in README | 33 passed, 0 failed, 0 skipped across seven suites |
| Offline second seed `0x37ac0211986eaa9` | 33 passed, including 1,024 runs per fuzz property |
| Stateful handler | 128 sequences of 48 calls, 6,144 calls with no reverts per run |
| Sepolia fork at block 12,417,977, verifier seed | 33 passed, 0 failed, 0 skipped |
| Offline rehearsal | Both applications in one call, 4,529,246 gas in the simulation |
| Slither high severity | 21 contracts analyzed, 0 results |
| Slither medium severity | Two diagnostics, dispositions below |

The external [ERC-6551 singleton](https://eips.ethereum.org/EIPS/eip-6551#registry) returned code on [Sepolia](https://sepolia.etherscan.io/address/0x000000006551c19487814612e58FE06813775758). At the tested block its runtime hash matched the published 571-byte program used offline. All eight predictions matched the singleton's own view and CREATE2 results. The protected deployment harness depends on the final manifest and factory inputs. The included deployment test exercises one-call construction, linkage, chain rejection and the runtime scan locally. The actual factory address predictions and launch gas check remain with IMD.

| Application | Runtime bytes | Initcode bytes including arguments |
| --- | ---: | ---: |
| PSTAccount | 3,469 | 3,497 |
| PSTRegistry | 18,446 | 19,148 |

The runtime scan rejected reachable DELEGATECALL, CALLCODE or SELFDESTRUCT. No launched application contains a reachable instance. The separate standard accounts created afterwards use an immutable delegation target, as specified by ERC-6551.

## Adversarial checks and disposition

- **Mint and accounting.** The full-supply test performs all 10,000 paid mints in two phases, verifies 50 ETH credited and tries to mint after an exit. It uses no counter override. The safe-mint receiver test forwards a tile during the callback, then returns the wrong selector. Ownership, history, issuance and payment all roll back. Reentry after a successful callback sees the completed effects. A rejecting treasury preserves the full debt. A callback that calls withdraw again cannot draw the same credit. The handler compares total fees with balances and actual receipts, and compares each wallet's ETH with its own deposit and withdrawal model. Forced donations are excluded from this equality.
- **Privilege boundaries.** Approved operators can transfer but cannot directly collapse, edit or burn. Safe transfer rejection restores approvals and history. A receiver forwarding an accepted transfer produces ordered transitions. Each binding is a new record. Changing the latest DID, pointer and wallet left the earlier entries, geometry hash and original placement intact after exit.
- **Binding and cycles.** A wrong chain, other collection, other token, different implementation, copied runtime at the wrong address, undeployed target, EOA and zero address all failed. All transfer overloads reject a live self-account. The registry also rejects retired wallets, nested accounts, undeployed supported self-addresses and a wallet buying its own new tile. The selected address has an explicit equality check in addition to bytecode detection. A simulated cyclic control response caused signer and signature checks to fail closed.
- **Wallet authority.** Independently encoded typed data matched the digest view. Cross-account, wrong-hash, high-s, malformed, old-owner and round-trip proofs failed. A contract owner could approve and revoke a digest. Reverting or short ERC-1271 responses were rejected. Wallet CALL failures bubble and undo the sequence increment. Approved NFT operators have no direct spending rights. ETH and an unrelated ERC-721 could be moved by the new holder. An account funded before deployment retained the value and only became spendable on selection.
- **Rendering.** Maximum input lengths pass and overlength or unsafe fields revert. Tests parse live and archived metadata. A separate serialization check decoded all 18 family and lifecycle combinations with strict base64, JSON and XML parsing. A visual inspection covered all six bound cards. No externally supplied field enters SVG markup.

### Findings addressed during validation

The first dependency graph imported unused arithmetic code that Slither classified as exponentiation instead of intentional XOR. Using the standalone string utility eliminated that dependency. No detector was suppressed.

On an early fork run the invariant fuzzer selected the TBA itself as transaction sender. Its reported balance rose despite a handler call with no effects. A minimal reproduction with only a balance read observed zero during the call and a positive balance after it, without calling the wallet or registry. The handler now uses the two funded participants as senders, checks each predicted account starts empty, and retains the balance equality after every operation. The fork and offline suites passed again. A separate test exercises intentional prefunding.

Slither's remaining medium diagnostics are reviewed as follows.

| Detector | Disposition |
| --- | --- |
| `divide-before-multiply` in OpenZeppelin Base64 | The padded encoding allocates four characters per complete or partial three-byte group. Rounding the input count up to groups first is required. All sampled cards decoded correctly. |
| `unused-return` on ECDSA.tryRecover | The signer and recover error are both checked. The omitted third value is the diagnostic argument describing an error. No failed recovery can authorize an owner. |

Foundry also warns about arbitrary destinations, event reentry and a revert inside a loop. The wallet is intended to spend to a destination chosen by the effective owner. It checks that owner on every invocation, increments state and emits before the call, and makes no later write. Ownership queries are static. The collection commits transfer and payment events before callbacks. The cycle loop is bounded to eight internally derived addresses and must reject immediately on a match.

## Gas

Direct cold-call tests include copying the URI return data. The largest observation across families at both string limits was 190,520 gas. The five-digit word tile at serial 10,000 with the same limits used 194,184 gas. Both are below 16,770,000. The rendering path reads only the current binding and never iterates over history.

Selected per-call maxima from the Sepolia fork gas report follow. These are workload observations including failures and callbacks. They should not be used as transaction limits.

| Function | Maximum observed gas |
| --- | ---: |
| mint | 325,895 |
| createAccount | 103,581 |
| collapse | 632,459 |
| transferFrom | 177,084 |
| updateAccount | 288,137 |
| withdraw | 57,965 |
| PSTAccount.execute | 156,299 |
| PSTAccount.isValidSignature | 25,725 |

## Remaining operational risks

- A sale transfers immediate wallet control. The seller may remove assets before settlement, leave spend allowances with third parties, or change the selected account. No custody or sale escrow is provided. Contract wallets choose their own ERC-1271 policy. Check the bound account, live balances and permissions at settlement.
- A retired account can be selected again. No recovery path exists after permanent exit. No on-chain check can certify every arbitrary custodian, future address or external contract's internal ownership graph.
- The DID and pointer are public assertions. They provide no proof of personal identity, PDS access, service availability or permanence of referenced material. Applications must authorize separately and enforce challenge expiry and replay prevention.
- No administrative override can correct a wrong deployment reference, rescue an inaccessible treasury or upgrade an account. Review the manifest order and dependency code before attestation. The live deployment and explorer checks remain outstanding.
