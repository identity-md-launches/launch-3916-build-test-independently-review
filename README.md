# Personal Superposition Token

Two non-upgradeable applications for Ethereum Sepolia, chain 11155111. One Personal Superposition Token (PST) is one ERC-721 tile with a permanent place value of 1. The collection starts empty. There is no administrator, fungible asset, distributor, auction, tax, pool, upgrade or recovery key.

## Launch handoff

IMD's contracts-only deployment is ordered as follows. Both constructors are nonpayable, with no follow-up initialization.

| Order | Application | Constructor inputs |
| --- | --- | --- |
| 1 | [PSTAccount](src/PSTAccount.sol) | None |
| 2 | [PSTRegistry](src/PSTRegistry.sol) | One address, the preceding `$contract:PSTAccount` |

The first address is shared implementation code. **Do not send assets to the implementation.** The collection takes the implementation address once, rejects zero and checks for code on first use. The deployer must verify the implementation bytecode and the collection's `accountImplementation()` reference. Neither constructor calls an external contract. Neither the deployer nor the treasury can change the rules. ABI exports are in [docs/abi](docs/abi).

A separate IMD step generates the manifest. After independent review and attestation, the authorized IMD deployer is responsible for the factory transaction, explorer verification and announcement of the two receipt addresses. No transaction, private key or factory access is needed to rehearse.

### Reproduce locally

Use Foundry with Solidity 0.8.26 available offline. The root profile uses Cancun, 200 optimizer runs, no bytecode hash or CBOR, no FFI and no filesystem permission for contracts. Everything imported is vendored as source.

```sh
forge build --offline --sizes
forge test --offline --fuzz-seed 0x89dd30ee39d10fc7744494a9152d87e41d6b3b907422ed106897b1060b62e273
forge fmt --check
forge script script/Rehearse.s.sol:Rehearse --offline --chain 11155111
slither . --exclude-informational --exclude-optimization --exclude-low --exclude-medium
```

The script simulates both CREATE2 deployments in one call, refuses another chain and never broadcasts. Its salts and addresses apply only to the simulation. The deployment test also scans reachable runtime opcodes and checks size limits. For an optional read-only fork run with the same seed and historic state as this review, use a Sepolia archive endpoint.

```sh
forge test --fork-url https://ethereum-sepolia-rpc.publicnode.com --fork-block-number 12417977 --no-storage-caching --fuzz-seed 0x89dd30ee39d10fc7744494a9152d87e41d6b3b907422ed106897b1060b62e273 -vv
```

### After launch

1. Verify chain, application bytecode, dependency order and the constants below. No owner-settable configuration exists.
2. Check that the external [ERC-6551 singleton](https://eips.ethereum.org/EIPS/eip-6551#registry) at `0x000000006551c19487814612e58FE06813775758` has runtime Keccak-256 `0xda1d5b06e579f9e42e59b00fbc22939896ecb38dc8830d40de0a2508fecd6735`. The collection checks this on creation. The offline tests install that published runtime only where no singleton exists. A different runtime fails the fixture. The singleton creates the standard immutable ERC-1167 accounts when users request them. No proxy is deployed as a launch application.
3. Confirm the treasury can call `withdraw()` and receive ETH. Its address is permanently fixed at `0x293a101C65A367263141E0F354f1c6fCD190CEf3`. A lost treasury key or a treasury that refuses ETH has no fallback payee.
4. Indexers should consume `Transfer`, `TransitionRecorded`, `BindingRecorded`, `Collapsed`, `ControlUnavailable` and [ERC-4906](https://eips.ethereum.org/EIPS/eip-4906) updates. Revalidate the current control revision before honoring any session. Do not infer personal identity, consent or DID control from possession of a tile.

## Registry workflow

- Call `mint(uint8 tileFamily)` with exactly **0.005 ETH**. The safe mint goes to the caller, with a receiver callback for contracts. No presale or reserved supply. IDs start at 1 and count lifetime issuance through 10,000. Each ID is also its canonical tile ID and laying order. `totalMinted()` never decreases. `totalSupply()` counts live tiles. Burning cannot reopen a serial.
- The whole fee increases `pendingWithdrawals(treasury)`. Only the credited caller can withdraw its balance, to itself. Failure restores the credit. ETH forcibly sent to the registry creates no claim. [ERC-2981](https://eips.ethereum.org/EIPS/eip-2981) reports the same treasury and the sale amount divided by 50, rounded down. Marketplaces pay that 200 bps royalty voluntarily. A transfer charges nothing.
- Query `account(id, salt)` to predict an address. Anyone can call `createAccount(id, salt)` for a live token. It returns the same account on repeats. Use a 32-byte unsigned integer salt from 0 through 7, with 0 a convenient first choice. At mint the registry lists the new tile's eight account addresses, and `tileOfAccount(address)` returns the tile for a listed address and zero for any other. The list is what lets a transfer recognise an account that has no code yet. It costs eight storage writes per mint: the offline suite measured a median of 423,462 gas for `mint`. The underlying singleton's five-argument tuple is (implementation, salt, chain ID, collection, token ID).
- As the **current holder**, call `collapse(uint256 tokenId, address tbaAccount, string atDid, string einPointer)` once with a deployed account. Address derivation and the full 173-byte runtime hash must both match. The creation caller acquires no rights. No ERC-721 approval suffices for collapse, edit or exit. A transfer approval does let its holder move the NFT and thereby change the controller.
- Only a bound tile accepts `updateDID(id, did)`, `updateEinPointer(id, pointer)` or `updateAccount(id, account)`. Each rejects a no-op, preserves the previous version and emits a refresh. Transfers preserve the seat's association. They do not convey a personal ATProto account or its credentials.
- `burn(id)` and `exit(id)` permanently end control. ERC-721 owner and metadata queries then revert. `tile(id)`, `tileURI(id)`, `stateOf(id)`, `controlUnavailable(id)`, transitions and any binding records survive. **Empty every account before exit.** Burned-token assets can become permanently unreachable.

`control(id)` returns the current ERC-721 holder, active TBA and revision. A zero active address means no active wallet. Read zero-based records with `transitionAt(id, index)` and `bindingAt(id, index)`, bounded by their respective counts. Revision is the transition count. A transition records kind, caller, from, to and binding version. Version 0 means UNBOUND. Version n refers to binding index n − 1. `bindingOf(id)` retrieves the latest version and reverts for unbound tiles. Each version preserves the two strings, chain, account and salt. The collection is the token contract, token and account share a chain, and the implementation and singleton are fixed across all versions.

Transfers and mints reject deployed standard token-bound accounts, including other tiles' wallets, and the collection, singleton and implementation addresses. Transfers and mints also reject the selected account by address and every address in `tileOfAccount`: all eight account addresses of every minted tile, the moved tile's own and any other tile's, deployed or not, and still after that tile's exit. This intentionally disallows nested TBA ownership, and two or more tiles cannot be locked in each other's supported accounts.

**What the cycle check cannot see.** An address has no code before CREATE2, so the registry recognises only the addresses it has listed. Three kinds of undeployed address are accepted as recipients:

- An account of this collection created directly at the singleton with a salt of 8 or more, the tile's own included. Such an account can never be selected, so a tile sent there can never move again. `controlUnavailable(id)` stays false and `control(id)` keeps naming that account as holder. There is no undo.
- An account created with another implementation. The tile then follows that implementation's rules. A standard one locks a tile held by its own account.
- A supported account of a tile that has not been minted yet. The tile waits there until that later tile is minted and its holder selects the account, who can then move it. The later tile can never be sent into the earlier tile's accounts, so this cannot close a loop.

Never send a tile to a token-bound account address of any kind. Indexers should treat a tile whose holder carries the ERC-6551 account runtime as having no controller. An arbitrary external custodian, nonstandard wallet or unrelated undeployed address can still strand an NFT. Check the recipient before transferring.

### Identity and metadata

The registry checks prefixes and a conservative ASCII alphabet, with at least one alphanumeric suffix character. Limits count the entire string in bytes. DID method syntax beyond this subset, DID ownership, resolution, proof verification and the mesh are off-chain responsibilities. All data and history are public.

| Field | Prefix | Maximum | Suffix characters |
| --- | --- | ---: | --- |
| Seat DID | `did:plc:` or `did:web:` | 128 | ASCII letters, digits, `-_.:` |
| Pointer | `ein:` | 256 | The same characters plus `/~@?=&+` |

`tokenURI` returns one UTF-8 JSON data URI with an inline base64 SVG. Strip `data:application/json;utf8,` and parse once. The JSON exposes `tile_id`, `layingOrder`, `tileFamily`, `words`, `place_value`, `state`, `holder_address`, `bound_key` (the TBA or null), `atDid`, `einPointer`, `controlUnavailable`, name and image. Only internally generated values enter the drawing. The permanent geometry commitment is Keccak-256 of ABI-encoded family, label and path. The rendered status may change.

| Family | Piece |
| ---: | --- |
| 0 | Penrose kite |
| 1 | Penrose dart |
| 2 | Pinwheel |
| 3 | ein-monotile Hat |
| 4 | Loop-tile |
| 5 | eintile word 02 through 24, cycling by serial |

The [linked design](https://pds.ein.place/drop/launch-20261223/pst-spec.md) fetched with SHA-256 `a0607458ed1f03e0653948b986624c21a52ef2e5eff162f7ca694e31e9497cd8`, matching the supplied prefix. The numbered assignment defines this paid, contracts-only collection. The wider design's two-tree drop, founder allocation, live quote, user interface, authentication service and mesh operation are outside this launch. The link describes house SVGs without providing the actual art files. [TileCard](src/TileCard.sol) draws original deterministic representations, including a five-bit word motif.

## Wallet integration

Use the selected account address with the PSTAccount ABI. Check `token()` for the correct chain, collection and ID, then check the collection's `control(id)`. Unselected accounts are inactive. A replaced account can be selected again by the new holder. Its balances and third-party approvals stay with it. Inspect all slots and revoke outstanding allowances before selling. Buyers should check assets, permissions and state again at settlement.

Only the active holder may use `execute(to, value, data, operation)`. Operation 0 uses CALL, increments `state()` and returns the target's bytes. Failure bubbles and rolls back. Other operations, zero targets and self-calls revert. The caller must interpret successful return data, including any application-level false result. Active wallets can receive ETH and safe ERC-721 transfers. `receive()` looks up the current holder on every payment, which never fits in the 2,300-gas stipend: a payer that uses `transfer` or `send`, including a WETH9-style `withdraw`, always fails when paying an account, also inside the holder's own `execute`. Nothing is lost, the amount stays with the payer. Pay with a plain call that forwards gas, and move WETH out as an ERC-20 to unwrap it elsewhere. The lookup stays because a plain payment to an unselected account, or to the account of an exited tile, could never be recovered. Counterfactual addresses can receive assets before deployment, so verify the intended binding before funding them.

For [ERC-1271](https://eips.ethereum.org/EIPS/eip-1271) validation, sign the result of `signatureDigest(hash)` and submit the original hash and proof to `isValidSignature(hash, proof)`. This is EIP-712 with domain name `PSTAccount`, version `1`, current chain ID and the account address. The type is `PSTMessage(bytes32 hash,uint256 revision)`. The collection revision changes on every transition, including transfer back to an earlier owner. Raw signatures on the input hash are rejected. A canonical 65-byte signature is checked against the holder's own key first, which also serves a holder EOA that carries an EIP-7702 delegation. When that does not match and the holder has code, the holder validates the wrapped digest via ERC-1271. Success returns `0x1626ba7e`, failure `0xffffffff`. A contract holder whose check fails having used up the gas it was given makes the account revert with `InsufficientGas()` instead of answering, so `0xffffffff` always means a refusal reached with gas to spare. A holder that burns all its gas on purpose therefore makes validation revert. `isValidSigner` accepts only the active nonzero holder.

Validation is read-only. The relying application must bind its purpose, origin, account, DID, nonce and expiry to the challenge, consume the nonce exactly once and revoke stale sessions. The account has no signature-based execution entry point. See [REVIEW.md](REVIEW.md) for tests and residual risks.

### Dependency provenance

The source bundle includes the required files from [OpenZeppelin Contracts v5.4.0](https://github.com/OpenZeppelin/openzeppelin-contracts/tree/v5.4.0/contracts), with the self-contained [Strings v4.7.3](https://github.com/OpenZeppelin/openzeppelin-contracts/blob/v4.7.3/contracts/utils/Strings.sol) for decimal and fixed-width address formatting. This avoids pulling unrelated arithmetic helpers into the build. Tests use [forge-std v1.9.7](https://github.com/foundry-rs/forge-std/tree/v1.9.7/src). Their licenses are included under `lib/`. No submodules, post-install steps, network imports or library linking are required.
