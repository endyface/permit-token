# Gas notes

Measured with solc 0.8.24, optimizer off, on a local devnet at 30 gwei.

| Entry point | Gas | Notes |
| --- | --- | --- |
| transfer | 51.2k | warm recipient |
| transfer | 68.9k | cold recipient, first touch |
| approve | 46.1k | new allowance slot |
| permit | 74.3k | includes ecrecover and the nonce bump |
| batchTransfer (8) | 231k | roughly linear after the first hop |

## Where the permit budget goes

- ecrecover: about 3k, unavoidable
- nonce write: 22.1k cold slot, 5k warm
- allowance write: 22.1k cold, refunded when reset to zero
- digest assembly: under 1k, the only storage read is the nonce

## Practical notes

- The relayer pays the gas for a permit; the holder pays nothing.
- A stale deadline reverts before ecrecover, so expired permits are cheap.
- Batching eight transfers saves roughly 20% against eight separate calls.
- The domain separator is cached, so chain id checks cost no extra storage read.
