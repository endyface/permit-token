// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice ERC-20 surface consumed by the permit flow.
interface IERC20Permit {
    /// @notice Emitted on every balance movement.
    event Transfer(address indexed from, address indexed to, uint256 value);

    /// @notice Emitted when an allowance is written.
    event Approval(address indexed owner, address indexed spender, uint256 value);

    function totalSupply() external view returns (uint256);

    function balanceOf(address account) external view returns (uint256);

    function allowance(address owner, address spender) external view returns (uint256);

    function approve(address spender, uint256 value) external returns (bool);

    function transfer(address to, uint256 value) external returns (bool);

    function transferFrom(address from, address to, uint256 value) external returns (bool);

    function permit(
        address owner,
        address spender,
        uint256 value,
        uint256 deadline,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external;

    function nonces(address owner) external view returns (uint256);

    function DOMAIN_SEPARATOR() external view returns (bytes32);
}

/// @notice secp256k1 recovery with the EIP-2 low-s guard.
library ECDSA {
    /// @dev Thrown when the signature is malleable or recovers to the zero address.
    error InvalidSignature();
    /// @dev Thrown when a packed signature is not exactly 65 bytes.
    error InvalidSignatureLength();

    uint256 internal constant HALF_ORDER =
        0x7fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0;

    /// @notice Recovers the signer from a split signature.
    function recover(bytes32 digest, uint8 v, bytes32 r, bytes32 s)
        internal
        pure
        returns (address signer)
    {
        if (uint256(s) > HALF_ORDER) revert InvalidSignature();
        if (v != 27 && v != 28) revert InvalidSignature();
        signer = ecrecover(digest, v, r, s);
        if (signer == address(0)) revert InvalidSignature();
    }

    /// @notice Recovers the signer from a packed 65-byte signature.
    function recover(bytes32 digest, bytes memory signature)
        internal
        pure
        returns (address signer)
    {
        if (signature.length != 65) revert InvalidSignatureLength();
        bytes32 r;
        bytes32 s;
        uint8 v;
        assembly {
            r := mload(add(signature, 0x20))
            s := mload(add(signature, 0x40))
            v := byte(0, mload(add(signature, 0x60)))
        }
        return recover(digest, v, r, s);
    }
}

/// @title PermitToken
/// @notice ERC-20 token whose allowances can be set by an off-chain signature.
/// @dev Self-contained: no imports, no proxy, no upgrade path.
contract PermitToken is IERC20Permit {
    /// @notice Human readable token name.
    string public constant name = "Permit Token";
    /// @notice Token ticker.
    string public constant symbol = "PRMT";
    /// @notice Base unit decimals.
    uint8 public constant decimals = 18;

    uint256 private constant MAX_SUPPLY = 1_000_000_000e18;

    bytes32 private constant PERMIT_TYPEHASH = keccak256(
        "Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"
    );

    /// @notice Deadline has already passed.
    error ExpiredDeadline(uint256 deadline, uint256 timestamp);
    /// @notice A zero address was supplied where one is not allowed.
    error ZeroAddress();
    /// @notice Sender is not the deploying account.
    error NotDeployer(address caller);
    /// @notice Balance too low for the requested transfer.
    error InsufficientBalance(address owner, uint256 balance, uint256 needed);
    /// @notice Allowance too low for the requested transfer.
    error InsufficientAllowance(address owner, address spender, uint256 allowance, uint256 needed);
    /// @notice Mint would push supply past the hard cap.
    error SupplyCapExceeded(uint256 requested, uint256 cap);
    /// @notice Array arguments have different lengths.
    error LengthMismatch(uint256 left, uint256 right);

    /// @notice Emitted when an allowance is set through a signature.
    event Permit(address indexed owner, address indexed spender, uint256 value, uint256 deadline);

    uint256 private _totalSupply;
    mapping(address => uint256) private _balances;
    mapping(address => mapping(address => uint256)) private _allowances;
    mapping(address => uint256) private _nonces;

    uint256 private immutable _initialChainId;
    bytes32 private immutable _initialDomainSeparator;
    address private immutable _deployer;

    /// @param initialSupply Units minted to the deployer, capped at MAX_SUPPLY.
    constructor(uint256 initialSupply) {
        if (initialSupply > MAX_SUPPLY) revert SupplyCapExceeded(initialSupply, MAX_SUPPLY);
        _deployer = msg.sender;
        _initialChainId = block.chainid;
        _initialDomainSeparator = _buildDomainSeparator();
        _mint(msg.sender, initialSupply);
    }

    modifier onlyDeployer() {
        if (msg.sender != _deployer) revert NotDeployer(msg.sender);
        _;
    }

    /// @inheritdoc IERC20Permit
    function totalSupply() external view returns (uint256) {
        return _totalSupply;
    }

    /// @inheritdoc IERC20Permit
    function balanceOf(address account) external view returns (uint256) {
        return _balances[account];
    }

    /// @inheritdoc IERC20Permit
    function allowance(address owner, address spender) external view returns (uint256) {
        return _allowances[owner][spender];
    }

    /// @inheritdoc IERC20Permit
    function nonces(address owner) external view returns (uint256) {
        return _nonces[owner];
    }

    /// @inheritdoc IERC20Permit
    function DOMAIN_SEPARATOR() external view returns (bytes32) {
        return _domainSeparator();
    }

    /// @inheritdoc IERC20Permit
    function approve(address spender, uint256 value) external returns (bool) {
        _approve(msg.sender, spender, value);
        return true;
    }

    /// @inheritdoc IERC20Permit
    function transfer(address to, uint256 value) external returns (bool) {
        _transfer(msg.sender, to, value);
        return true;
    }

    /// @inheritdoc IERC20Permit
    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        _spendAllowance(from, msg.sender, value);
        _transfer(from, to, value);
        return true;
    }

    /// @inheritdoc IERC20Permit
    /// @dev Checks the deadline before recovery so stale permits revert cheaply.
    function permit(
        address owner,
        address spender,
        uint256 value,
        uint256 deadline,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external {
        if (deadline < block.timestamp) revert ExpiredDeadline(deadline, block.timestamp);
        if (owner == address(0)) revert ZeroAddress();

        bytes32 digest = _permitDigest(owner, spender, value, deadline);
        if (ECDSA.recover(digest, v, r, s) != owner) revert ECDSA.InvalidSignature();

        unchecked {
            _nonces[owner] += 1;
        }
        _approve(owner, spender, value);
        emit Permit(owner, spender, value, deadline);
    }

    /// @notice Sends one amount to many recipients in a single transaction.
    function batchTransfer(address[] calldata recipients, uint256[] calldata amounts)
        external
        returns (bool)
    {
        if (recipients.length != amounts.length) {
            revert LengthMismatch(recipients.length, amounts.length);
        }
        for (uint256 i = 0; i < recipients.length; ++i) {
            _transfer(msg.sender, recipients[i], amounts[i]);
        }
        return true;
    }

    /// @notice Mints new units to a recipient, respecting the hard cap.
    function mint(address to, uint256 value) external onlyDeployer returns (bool) {
        if (_totalSupply + value > MAX_SUPPLY) {
            revert SupplyCapExceeded(_totalSupply + value, MAX_SUPPLY);
        }
        _mint(to, value);
        return true;
    }

    /// @notice Current permit digest for an owner, useful for off-chain signing.
    function permitDigest(address owner, address spender, uint256 value, uint256 deadline)
        external
        view
        returns (bytes32)
    {
        return _permitDigest(owner, spender, value, deadline);
    }

    function _permitDigest(address owner, address spender, uint256 value, uint256 deadline)
        private
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encodePacked(
                hex"1901",
                _domainSeparator(),
                keccak256(
                    abi.encode(PERMIT_TYPEHASH, owner, spender, value, _nonces[owner], deadline)
                )
            )
        );
    }

    function _transfer(address from, address to, uint256 value) private {
        if (to == address(0)) revert ZeroAddress();
        uint256 balance = _balances[from];
        if (balance < value) revert InsufficientBalance(from, balance, value);
        unchecked {
            _balances[from] = balance - value;
        }
        _balances[to] += value;
        emit Transfer(from, to, value);
    }

    function _approve(address owner, address spender, uint256 value) private {
        if (owner == address(0)) revert ZeroAddress();
        if (spender == address(0)) revert ZeroAddress();
        _allowances[owner][spender] = value;
        emit Approval(owner, spender, value);
    }

    function _spendAllowance(address owner, address spender, uint256 value) private {
        uint256 current = _allowances[owner][spender];
        if (current != type(uint256).max) {
            if (current < value) revert InsufficientAllowance(owner, spender, current, value);
            unchecked {
                _allowances[owner][spender] = current - value;
            }
        }
    }

    function _mint(address to, uint256 value) private {
        if (to == address(0)) revert ZeroAddress();
        _totalSupply += value;
        _balances[to] += value;
        emit Transfer(address(0), to, value);
    }

    function _buildDomainSeparator() private view returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256(
                    "EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"
                ),
                keccak256(bytes(name)),
                keccak256("1"),
                block.chainid,
                address(this)
            )
        );
    }

    function _domainSeparator() private view returns (bytes32) {
        if (block.chainid == _initialChainId) {
            return _initialDomainSeparator;
        }
        return _buildDomainSeparator();
    }
}
