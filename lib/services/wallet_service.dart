
// ============================================================================
// WALLET SERVICE - services/wallet_service.dart
// ============================================================================

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:web3dart/web3dart.dart';
import 'package:http/http.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:bip39/bip39.dart' as bip39;
import 'package:ed25519_hd_key/ed25519_hd_key.dart';
import 'package:hex/hex.dart';
import 'dart:math';
import 'dart:typed_data';

enum WalletType {
  metamask,
  walletConnect,
  coinbase,
  trust,
  embedded, // Generated within app
}

enum ConnectionStatus {
  disconnected,
  connecting,
  connected,
  error,
}

class WalletService extends ChangeNotifier {
  // Arc Network Configuration
  static const String _arcRpcUrl = 'https://rpc.testnet.arc.network'; // Replace with actual RPC
  static const int _arcChainId = 5042002; // Replace with Arc's actual chain ID
  static const String _usdcContractAddress = '0x3600000000000000000000000000000000000000'; // Example USDC
  static const String _faucetUrl = 'https://faucet.circle.com';

  // Secure Storage
  final _storage = const FlutterSecureStorage();

  // State
  ConnectionStatus _status = ConnectionStatus.disconnected;
  WalletType? _walletType;
  String? _address;
  EthereumAddress? _ethereumAddress;
  EthPrivateKey? _privateKey;
  Web3Client? _web3Client;
  EtherAmount? _balance;
  String? _mnemonic;

  // Getters
  ConnectionStatus get status => _status;
  WalletType? get walletType => _walletType;
  String? get address => _address;
  String get shortAddress => _address != null
      ? '${_address!.substring(0, 6)}...${_address!.substring(_address!.length - 4)}'
      : '';
  EtherAmount? get balance => _balance;
  String get balanceInUsdc {
    if (_balance == null) return '0.00';
    // USDC has 6 decimals, convert from wei (18 decimals)
    final weiValue = _balance!.getInWei;
    final divisor = BigInt.from(10).pow(12);
    final value = weiValue ~/ divisor; // Integer division
    final usdcValue = value.toDouble() / 1000000.0;
    return usdcValue.toStringAsFixed(2);
  }
  bool get isConnected => _status == ConnectionStatus.connected;

  WalletService() {
    _initializeWeb3Client();
    _loadStoredWallet();
  }

  // ============================================================================
  // INITIALIZATION
  // ============================================================================

  void _initializeWeb3Client() {
    _web3Client = Web3Client(_arcRpcUrl, Client());
  }

  Future<void> _loadStoredWallet() async {
    try {
      final storedAddress = await _storage.read(key: 'wallet_address');
      final storedPrivateKey = await _storage.read(key: 'private_key');
      final storedWalletType = await _storage.read(key: 'wallet_type');
      final storedMnemonic = await _storage.read(key: 'mnemonic');

      if (storedAddress != null && storedPrivateKey != null) {
        _address = storedAddress;
        _ethereumAddress = EthereumAddress.fromHex(storedAddress);
        _privateKey = EthPrivateKey.fromHex(storedPrivateKey);
        _mnemonic = storedMnemonic;
        _walletType = WalletType.values.firstWhere(
              (e) => e.toString() == storedWalletType,
          orElse: () => WalletType.embedded,
        );
        _status = ConnectionStatus.connected;
        await _updateBalance();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error loading stored wallet: $e');
    }
  }



  // ============================================================================
  // WALLET CONNECTION METHODS
  // =========================================================================

  Future<bool> connectMetaMask() async {
    try {
      _status = ConnectionStatus.connecting;
      notifyListeners();

      // For mobile: Deep link to MetaMask
      if (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) {

        final deepLink = Uri.parse(
            'https://metamask.app.link/dapp/swiftarc.app/connect'
        );

        if (await canLaunchUrl(deepLink)) {
          await launchUrl(deepLink, mode: LaunchMode.externalApplication);
          return true;
        }
      }

      throw UnimplementedError('Web MetaMask connection requires additional setup');

    } catch (e) {
      _status = ConnectionStatus.error;
      notifyListeners();
      debugPrint('MetaMask connection error: $e');
      return false;
    }
  }

  Future<bool> connectWalletConnect() async {
    try {
      _status = ConnectionStatus.connecting;
      notifyListeners();

      throw UnimplementedError(
          'WalletConnect requires additional package setup'
      );

    } catch (e) {
      _status = ConnectionStatus.error;
      notifyListeners();
      debugPrint('WalletConnect error: $e');
      return false;
    }
  }

  Future<bool> connectCoinbase() async {
    try {
      _status = ConnectionStatus.connecting;
      notifyListeners();

      final deepLink = Uri.parse(
          'https://go.cb-w.com/dapp?cb_url=swiftarc.app/connect'
      );

      if (await canLaunchUrl(deepLink)) {
        await launchUrl(deepLink, mode: LaunchMode.externalApplication);
        return true;
      }

      throw Exception('Cannot launch Coinbase Wallet');

    } catch (e) {
      _status = ConnectionStatus.error;
      notifyListeners();
      debugPrint('Coinbase connection error: $e');
      return false;
    }
  }

  Future<bool> connectTrustWallet() async {
    try {
      _status = ConnectionStatus.connecting;
      notifyListeners();

      final deepLink = Uri.parse(
          'trust://open_url?coin_id=60&url=swiftarc.app/connect'
      );

      if (await canLaunchUrl(deepLink)) {
        await launchUrl(deepLink, mode: LaunchMode.externalApplication);
        return true;
      }

      throw Exception('Cannot launch Trust Wallet');

    } catch (e) {
      _status = ConnectionStatus.error;
      notifyListeners();
      debugPrint('Trust Wallet connection error: $e');
      return false;
    }
  }

  // ============================================================================
  // CREATE NEW WALLET (Embedded)
  // ============================================================================

  Future<Map<String, String>> createNewWallet() async {
    try {
      _status = ConnectionStatus.connecting;
      notifyListeners();

      // Generate mnemonic
      final mnemonic = bip39.generateMnemonic();
      final seed = bip39.mnemonicToSeed(mnemonic);

      // Derive Ethereum key from seed (m/44'/60'/0'/0/0)
      final master = await ED25519_HD_KEY.getMasterKeyFromSeed(seed);

      // Convert master.key (List<int>) to hex string
      final privateKeyHex = HEX.encode(master.key);
      final privateKey = EthPrivateKey.fromHex(privateKeyHex);
      final address = await privateKey.address;

      // Store securely
      await _storage.write(key: 'private_key', value: privateKeyHex);
      await _storage.write(key: 'wallet_address', value: address.hex);
      await _storage.write(key: 'wallet_type', value: WalletType.embedded.toString());
      await _storage.write(key: 'mnemonic', value: mnemonic);

      // Update state
      _privateKey = privateKey;
      _ethereumAddress = address;
      _address = address.hex;
      _walletType = WalletType.embedded;
      _mnemonic = mnemonic;
      _status = ConnectionStatus.connected;

      await _updateBalance();
      notifyListeners();

      return {
        'address': address.hex,
        'mnemonic': mnemonic,
        'warning': '⚠️ SAVE YOUR RECOVERY PHRASE - YOU CANNOT RECOVER IT LATER',
      };

    } catch (e) {
      _status = ConnectionStatus.error;
      notifyListeners();
      debugPrint('Wallet creation error: $e');
      rethrow;
    }
  }

  // ============================================================================
  // IMPORT EXISTING WALLET
  // ============================================================================

  Future<bool> importWalletFromPrivateKey(String privateKeyHex) async {
    try {
      _status = ConnectionStatus.connecting;
      notifyListeners();

      // Remove 0x prefix if present
      final cleanKey = privateKeyHex.startsWith('0x')
          ? privateKeyHex.substring(2)
          : privateKeyHex;

      final privateKey = EthPrivateKey.fromHex(cleanKey);
      final address = await privateKey.address;

      await _storage.write(key: 'private_key', value: cleanKey);
      await _storage.write(key: 'wallet_address', value: address.hex);
      await _storage.write(key: 'wallet_type', value: WalletType.embedded.toString());

      _privateKey = privateKey;
      _ethereumAddress = address;
      _address = address.hex;
      _walletType = WalletType.embedded;
      _status = ConnectionStatus.connected;

      await _updateBalance();
      notifyListeners();
      return true;

    } catch (e) {
      _status = ConnectionStatus.error;
      notifyListeners();
      debugPrint('Import wallet error: $e');
      return false;
    }
  }

  Future<bool> importWalletFromMnemonic(String mnemonic) async {
    try {
      _status = ConnectionStatus.connecting;
      notifyListeners();

      // Validate mnemonic
      if (!bip39.validateMnemonic(mnemonic)) {
        throw Exception('Invalid mnemonic phrase');
      }

      final seed = bip39.mnemonicToSeed(mnemonic);
      final master = await ED25519_HD_KEY.getMasterKeyFromSeed(seed);

      // Convert master.key (List<int>) to hex string
      final privateKeyHex = HEX.encode(master.key);
      final privateKey = EthPrivateKey.fromHex(privateKeyHex);
      final address = await privateKey.address;

      await _storage.write(key: 'private_key', value: privateKeyHex);
      await _storage.write(key: 'wallet_address', value: address.hex);
      await _storage.write(key: 'wallet_type', value: WalletType.embedded.toString());
      await _storage.write(key: 'mnemonic', value: mnemonic);

      _privateKey = privateKey;
      _ethereumAddress = address;
      _address = address.hex;
      _walletType = WalletType.embedded;
      _mnemonic = mnemonic;
      _status = ConnectionStatus.connected;

      await _updateBalance();
      notifyListeners();
      return true;

    } catch (e) {
      _status = ConnectionStatus.error;
      notifyListeners();
      debugPrint('Import from mnemonic error: $e');
      return false;
    }
  }
  Future<Map<String, String>> createWalletFromSeed(String seedHex) async {
    try {
      debugPrint('🔄 WalletService: Creating wallet from seed...');
      _status = ConnectionStatus.connecting;
      notifyListeners();

      // Use first 64 characters as private key (or pad if shorter)
      final privateKeyHex = seedHex.length > 64
          ? seedHex.substring(0, 64)
          : seedHex.padRight(64, '0');

      debugPrint('🔄 WalletService: Creating EthPrivateKey...');
      final privateKey = EthPrivateKey.fromHex(privateKeyHex);

      debugPrint('🔄 WalletService: Getting address...');
      final address = await privateKey.address;

      debugPrint('🔄 WalletService: Storing credentials...');
      // Store securely
      await _storage.write(key: 'private_key', value: privateKeyHex);
      await _storage.write(key: 'wallet_address', value: address.hex);
      await _storage.write(key: 'wallet_type', value: WalletType.embedded.toString());

      // Update state
      _privateKey = privateKey;
      _ethereumAddress = address;
      _address = address.hex;
      _walletType = WalletType.embedded;
      _status = ConnectionStatus.connected;

      debugPrint('🔄 WalletService: Updating balance...');
      await _updateBalance();

      debugPrint('✅ WalletService: Wallet created successfully!');
      notifyListeners();

      return {
        'address': address.hex,
        'privateKey': privateKeyHex,
      };
    } catch (e, stackTrace) {
      _status = ConnectionStatus.error;
      notifyListeners();
      debugPrint('❌ WalletService: Wallet creation from seed error: $e');
      debugPrint('Stack trace: $stackTrace');
      rethrow;
    }
  }
  // ============================================================================
  // BALANCE & TRANSACTIONS
  // ============================================================================

  Future<void> _updateBalance() async {
    if (_ethereumAddress == null || _web3Client == null) return;

    try {
      // On Arc, native balance IS USDC (not ETH)
      // So we just get the native balance directly
      final nativeBalance = await _web3Client!.getBalance(_ethereumAddress!);
      _balance = nativeBalance;

      debugPrint('💰 Balance: ${nativeBalance.getInWei} wei');
      debugPrint('💵 Balance: $balanceInUsdc USDC');

      notifyListeners();
    } catch (e) {
      debugPrint('❌ Balance update error: $e');
    }
  }


  // Add this method to your WalletService class if it doesn't exist

  /// Create wallet from deterministic seed

  Future<String?> sendUsdc(String toAddress, double amount) async {
    if (_privateKey == null || _web3Client == null) {
      throw Exception('Wallet not connected');
    }

    try {
      debugPrint('🔄 Sending $amount USDC to $toAddress');

      // Convert amount to wei (18 decimals on Arc, not 6!)
      // Arc uses 18 decimals for USDC
      final amountInWei = EtherAmount.fromUnitAndValue(
        EtherUnit.ether,
        (amount * 1000000000000000000).toInt(),
      );

      debugPrint('💰 Amount in wei: ${amountInWei.getInWei}');

      // Create the transaction
      final transaction = Transaction(
        to: EthereumAddress.fromHex(toAddress),
        value: amountInWei,
      );

      // Send the transaction
      debugPrint('📤 Sending transaction...');
      final txHash = await _web3Client!.sendTransaction(
        _privateKey!,
        transaction,
        chainId: _arcChainId,
      );

      debugPrint('✅ Transaction sent! Hash: $txHash');
      //debugPrint('🔗 View on explorer: $_explorerUrl/tx/$txHash');

      // Wait a bit for transaction to be mined (Arc has sub-second finality!)
      await Future.delayed(const Duration(seconds: 2));

      // Refresh balance
      await _updateBalance();

      return txHash;

    } catch (e, stackTrace) {
      debugPrint('❌ Send USDC error: $e');
      debugPrint('Stack trace: $stackTrace');
      rethrow;
    }
  }



  Future<List<Map<String, dynamic>>> getTransactionHistory() async {
    if (_address == null) return [];

    try {
      // TODO: Implement transaction history fetching
      // This would typically use an indexer API or events
      return [];
    } catch (e) {
      debugPrint('Transaction history error: $e');
      return [];
    }
  }

  // ============================================================================
  // UTILITY METHODS
  // ============================================================================

  String? getMnemonic() {
    return _mnemonic;
  }

  Future<void> refreshBalance() async {
    await _updateBalance();
  }



  Future<void> disconnect() async {
    await _storage.deleteAll();
    _status = ConnectionStatus.disconnected;
    _walletType = null;
    _address = null;
    _ethereumAddress = null;
    _privateKey = null;
    _balance = null;
    _mnemonic = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _web3Client?.dispose();
    super.dispose();
  }
}