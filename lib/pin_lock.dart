import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'util.dart';

const Color _indigo = cIndigo;
const Color _bg = cBg;

String _pinHash(String pin) => sha256.convert(utf8.encode(pin)).toString();

Future<String?> _storedPinHash() async {
  final p = await SharedPreferences.getInstance();
  return p.getString('app_pin_hash');
}

Future<void> _storePin(String pin) async {
  final p = await SharedPreferences.getInstance();
  await p.setString('app_pin_hash', _pinHash(pin));
}

/// App-entry PIN gate (cold start only).
/// First launch: set a 4-digit PIN (enter + confirm).
/// Later launches: enter the PIN to unlock.
class PinGate extends StatefulWidget {
  final Widget child;
  const PinGate({super.key, required this.child});
  @override
  State<PinGate> createState() => _PinGateState();
}

class _PinGateState extends State<PinGate> {
  bool _loading = true;
  bool _hasPin = false;
  bool _unlocked = false;
  bool _confirmPhase = false; // setup: entering the PIN a second time
  String _entered = '';
  String _firstPin = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final hash = await _storedPinHash();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _hasPin = hash != null && hash.isNotEmpty;
    });
  }

  void _onDigit(String d) {
    if (_entered.length >= 4) return;
    final next = _entered + d;
    setState(() {
      _entered = next;
      _error = null;
    });
    if (next.length == 4) {
      // Small delay so the 4th dot is visible before the transition.
      Future.delayed(const Duration(milliseconds: 120), () => _submit(next));
    }
  }

  void _onDelete() {
    if (_entered.isEmpty) return;
    setState(() => _entered = _entered.substring(0, _entered.length - 1));
  }

  Future<void> _submit(String pin) async {
    if (!mounted) return;
    if (_hasPin) {
      final hash = await _storedPinHash();
      if (!mounted) return;
      if (_pinHash(pin) == hash) {
        setState(() => _unlocked = true);
      } else {
        setState(() {
          _entered = '';
          _error = 'ভুল পিন, আবার চেষ্টা করুন';
        });
      }
      return;
    }
    // Setup flow.
    if (!_confirmPhase) {
      setState(() {
        _firstPin = pin;
        _entered = '';
        _confirmPhase = true;
      });
      return;
    }
    if (pin == _firstPin) {
      await _storePin(pin);
      if (!mounted) return;
      setState(() => _unlocked = true);
    } else {
      setState(() {
        _entered = '';
        _firstPin = '';
        _confirmPhase = false;
        _error = 'পিন মিলছে না — আবার প্রথম থেকে দিন';
      });
    }
  }

  Widget _dots() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 4; i++)
          Container(
            width: 16,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 7),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < _entered.length ? _indigo : Colors.transparent,
              border: Border.all(
                  color: _error != null ? const Color(0xFFDC2626) : _indigo,
                  width: 2),
            ),
          ),
      ],
    );
  }

  Widget _key(String label, VoidCallback? onTap, {Widget? child}) {
    return SizedBox(
      width: 76,
      height: 76,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 1,
        shadowColor: const Color(0x14000000),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Center(
            child: child ??
                Text(bn(label),
                    style: const TextStyle(
                        fontSize: 27, fontWeight: FontWeight.w600)),
          ),
        ),
      ),
    );
  }

  Widget _keypad() {
    Widget row(List<Widget> keys) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < keys.length; i++) ...[
                if (i > 0) const SizedBox(width: 18),
                keys[i],
              ],
            ],
          ),
        );
    return Column(
      children: [
        row([_key('1', () => _onDigit('1')), _key('2', () => _onDigit('2')), _key('3', () => _onDigit('3'))]),
        row([_key('4', () => _onDigit('4')), _key('5', () => _onDigit('5')), _key('6', () => _onDigit('6'))]),
        row([_key('7', () => _onDigit('7')), _key('8', () => _onDigit('8')), _key('9', () => _onDigit('9'))]),
        row([
          const SizedBox(width: 76, height: 76),
          _key('0', () => _onDigit('0')),
          _key('', _onDelete,
              child: const Icon(Icons.backspace_outlined, size: 24)),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_unlocked) return widget.child;
    if (_loading) {
      return const Scaffold(
        backgroundColor: _bg,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final title = _hasPin
        ? 'পিন দিন'
        : (_confirmPhase ? 'পিনটি আবার দিন' : 'নতুন পিন সেট করুন');
    final subtitle = _hasPin
        ? 'চালিয়ে যেতে আপনার ৪-সংখ্যার পিন দিন'
        : (_confirmPhase
            ? 'নিশ্চিত করতে একই পিন আবার দিন'
            : 'নিরাপত্তার জন্য একটি ৪-সংখ্যার পিন সেট করুন');
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.white, Color(0xFFE9F7EF), Color(0xFFEFF0FD)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: Image.asset('assets/logo.png', fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('MF English Academy',
                    style:
                        TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
                const SizedBox(height: 22),
                Text(title,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.grey)),
                const SizedBox(height: 22),
                _dots(),
                SizedBox(
                  height: 26,
                  child: _error == null
                      ? null
                      : Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(_error!,
                              style: const TextStyle(
                                  color: Color(0xFFDC2626),
                                  fontWeight: FontWeight.w600)),
                        ),
                ),
                const SizedBox(height: 10),
                _keypad(),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }
}

/// Change-PIN flow used from the Settings page:
/// verify old PIN → new PIN → confirm new PIN.
Future<void> showChangePinDialog(BuildContext context) async {
  final oldCtrl = TextEditingController();
  final newCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  String? error;
  bool saving = false;

  InputDecoration dec(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: const Color(0xFFF7F7FB),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );

  final done = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        Future<void> submit() async {
          final oldPin = oldCtrl.text.trim();
          final newPin = newCtrl.text.trim();
          final confirmPin = confirmCtrl.text.trim();
          final stored = await _storedPinHash();
          if (stored != null && _pinHash(oldPin) != stored) {
            setLocal(() => error = 'বর্তমান পিন ভুল হয়েছে');
            return;
          }
          if (!RegExp(r'^\d{4}$').hasMatch(newPin)) {
            setLocal(() => error = 'নতুন পিন ঠিক ৪ সংখ্যার হতে হবে');
            return;
          }
          if (newPin != confirmPin) {
            setLocal(() => error = 'নতুন পিন দুইবার মিলছে না');
            return;
          }
          setLocal(() {
            saving = true;
            error = null;
          });
          await _storePin(newPin);
          if (ctx.mounted) Navigator.pop(ctx, true);
        }

        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text('অ্যাপ পিন পরিবর্তন'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: oldCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: dec('বর্তমান পিন'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: newCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: dec('নতুন পিন (৪ সংখ্যা)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: dec('নতুন পিন আবার দিন'),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!,
                    style: const TextStyle(color: Color(0xFFDC2626))),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('বাতিল'),
            ),
            FilledButton(
              onPressed: saving ? null : submit,
              child: saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2.5))
                  : const Text('পরিবর্তন করুন'),
            ),
          ],
        );
      },
    ),
  );
  oldCtrl.dispose();
  newCtrl.dispose();
  confirmCtrl.dispose();
  if (done == true && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('পিন পরিবর্তন হয়েছে')));
  }
}
