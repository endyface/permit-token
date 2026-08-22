// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title PermitToken
/// @notice ERC-20 skeleton; the signed permit path lands in the next commit.
contract PermitToken {
    /// @notice Human readable token name.
    string public constant name = "Permit Token";
    /// @notice Token ticker.
    string public constant symbol = "PRMT";
    /// @notice Base unit decimals.
    uint8 public constant decimals = 18;

    uint256 private constant MAX_SUPPLY = 1_000_000_000e18;

    /// @notice A zero address was supplied where one is not allowed.
    error ZeroAddress();
    /// @notice Balance too low for the requested transfer.
    error InsufficientBalance(address owner, uint256 balance, uint256 needed);
    /// @notice Allowance too low for the requested transfer.
    error InsufficientAllowance(address owner, address spender, uint256 allowance, uint256 needed);
    /// @notice Mint would push supply past the hard cap.
    error SupplyCapExceeded(uint256 requested, uint256 cap);

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    uint256 private _totalSupply;
    mapping(address => uint256) private _balances;
    mapping(address => mapping(address => uint256)) private _allowances;

    /// @param initialSupply Units minted to the deployer, capped at MAX_SUPPLY.
    constructor(uint256 initialSupply) {
        if (initialSupply > MAX_SUPPLY) revert SupplyCapExceeded(initialSupply, MAX_SUPPLY);
        _mint(msg.sender, initialSupply);
    }

    function totalSupply() external view returns (uint256) {
        return _totalSupply;
    }

    function balanceOf(address account) external view returns (uint256) {
        return _balances[account];
    }

    function allowance(address owner, address spender) external view returns (uint256) {
        return _allowances[owner][spender];
    }

    function approve(address spender, uint256 value) external returns (bool) {
        _approve(msg.sender, spender, value);
        return true;
    }

    function transfer(address to, uint256 value) external returns (bool) {
        _transfer(msg.sender, to, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        _spendAllowance(from, msg.sender, value);
        _transfer(from, to, value);
        return true;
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
}
