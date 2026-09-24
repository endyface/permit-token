# Deploy checklist

- [ ] `solc --bin --abi PermitToken.sol` is clean on the target compiler
- [ ] initial supply is at or below the 1e27 hard cap
- [ ] deployer key is the account expected by `mint`
- [ ] `DOMAIN_SEPARATOR()` matches the target chain id
- [ ] the ABI from `scripts/abi.py` is archived with the release notes
- [ ] the permit deadline used by the launch script is in the future
- [ ] launch router allowance is set through `permit`, never `approve`
