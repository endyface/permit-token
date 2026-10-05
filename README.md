# permit-token

Gasless approvals for an ERC-20. The holder signs an EIP-2612 permit off-chain and
anyone can submit it; the token writes the allowance and bumps the nonce.

## Quick start

```sh
git clone https://github.com/endyface/permit-token
cd permit-token
solc --bin --abi PermitToken.sol -o build
python3 scripts/abi.py
```

`scripts/abi.py` shells out to `solc --abi` and drops the JSON in `build/permit-token.json`:

```
$ python3 scripts/abi.py
14 entries -> build/permit-token.json
```

## Permit digest

The signed payload is the EIP-712 digest below. `nonces(owner)` is part of it, so a
replayed signature fails the `signer != owner` check on the second submission.

```
keccak256(0x1901 || DOMAIN_SEPARATOR || structHash)
structHash = keccak256(PERMIT_TYPEHASH, owner, spender, value, nonce, deadline)
```

The domain separator is cached at deploy time and rebuilt only when `block.chainid`
changes, which keeps forks and testnets from cross-replaying signatures.

## Options

| Parameter | Type | Notes |
| --- | --- | --- |
| owner | address | signer, must be non-zero |
| spender | address | allowance target |
| value | uint256 | allowance written verbatim |
| deadline | uint256 | reverts with `ExpiredDeadline` once passed |
| v, r, s | uint8, bytes32, bytes32 | low-s enforced, v must be 27 or 28 |

`type(uint256).max` allowances skip the decrement in `transferFrom`, which is the
usual infinite-approval pattern.

## Examples

Approve 500 units for a router without a transaction from the holder:

```
permit(holder, router, 500e18, 1735689600, 28, 0xabc..., 0xdef...)
```

Batch a payout to many addresses in one call:

```
batchTransfer([0xaaa..., 0xbbb...], [1e18, 2e18])
```

## Project layout

```
PermitToken.sol      token, EIP-2612 permit, ECDSA guard
scripts/abi.py       solc ABI dump
docs/gas-notes.md    measured gas per entry point
deploy/checklist.md  pre-deploy checks
```

## Development & tests

There is no test harness in the repo; `solc --bin --abi PermitToken.sol` is the
gate. Run it before every commit, then check the ABI diff in `build/`.

## Limitations & license

No proxy, no batching across owners, no ERC-1271 contract signatures.
MIT licensed, see `LICENSE`.
