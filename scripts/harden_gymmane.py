#!/usr/bin/env python3
"""Fail-closed hardening for the exact audited GymMane source revision."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(sys.argv[1]).resolve()
PROFILE = sys.argv[2] if len(sys.argv) > 2 else 'full'
if PROFILE not in ('baseline', 'sovereign', 'full'):
    raise SystemExit('Unknown hardening profile')
EXPECTED = "363ff5e5a56169bdf5335bb75b16c151aa69258f"
actual = subprocess.check_output(["git", "-C", str(ROOT), "rev-parse", "HEAD"], text=True).strip()
if actual != EXPECTED:
    raise SystemExit(f"Unexpected upstream commit: {actual}")

def replace(path, old, new):
    p = ROOT / path
    s = p.read_text(encoding="utf-8")
    if s.count(old) != 1:
        raise SystemExit(f"Patch anchor not unique in {path}: {old[:100]!r}")
    p.write_text(s.replace(old, new, 1), encoding="utf-8")

def create(path, content):
    p = ROOT / path
    if p.exists():
        raise SystemExit(f"Refusing to overwrite {path}")
    p.write_text(content, encoding="utf-8")

K = "android/app/src/main/kotlin/com/gymmane/app/"
M = "android/app/src/main/AndroidManifest.xml"

# Deny Internet even if dependency manifests try to add the permission.
anchor = '<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" tools:node="remove"/>'
replace(M, anchor, anchor + '\n    <uses-permission android:name="android.permission.INTERNET" tools:node="remove"/>')
replace(M, 'android:allowBackup="false"', 'android:allowBackup="false"\n        android:usesCleartextTraffic="false"')
if PROFILE == 'baseline':
    print('Applied minimal offline baseline; original data and integrations unchanged.')
    sys.exit(0)

# Do not read arbitrary file:// URIs supplied by an exported activity.
replace(M, '                <data android:scheme="file"/>\n', '')
if PROFILE == 'sovereign':
    # Preserve the inner stream body so sovereign/apply_stability.py can install BoundedTextImport.
    replace(K + "MainActivity.kt",
        '    private fun readText(uri: Uri): String? = try {',
        '    private fun readText(uri: Uri): String? = if (uri.scheme != "content") null else try {')
else:
    replace(K + "MainActivity.kt",
        '''    private fun readText(uri: Uri): String? = try {
        contentResolver.openInputStream(uri)?.use { stream ->
            val bytes = stream.readBytes()
            if (bytes.size > 2_000_000) null else String(bytes, Charsets.UTF_8)
        }
    } catch (e: Exception) {
        null
    }''',
        '''    private fun readText(uri: Uri): String? = if (uri.scheme != "content") null else try {
        contentResolver.openInputStream(uri)?.use { stream ->
            val limit = 2_000_000
            val out = java.io.ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            var remaining = limit
            while (true) {
                val count = stream.read(buffer, 0, minOf(buffer.size, remaining + 1))
                if (count < 0) break
                if (count > remaining) return@use null
                if (count == 0) continue
                out.write(buffer, 0, count)
                remaining -= count
            }
            String(out.toByteArray(), Charsets.UTF_8)
        }
    } catch (e: Exception) {
        null
    }''')

# Bluetooth: authenticated RFCOMM only; bonded peers only; do not silently
# fall back to another device after the first successful exchange.
W = K + "WatchLinkBridge.kt"
replace(W, '        accept(gen) { a.listenUsingInsecureRfcommWithServiceRecord(NAME, OPEN) }\n', '')
replace(W, '    private val OPEN: UUID = UUID.fromString("6a0f3c1e-5b7d-4e2a-9c41-8d2f7b1e6a54")\n', '')
replace(W, '''    private fun serve(sock: BluetoothSocket) {
        try {
            val input''', '''    private fun serve(sock: BluetoothSocket) {
        try {
            if (sock.remoteDevice.bondState != BluetoothDevice.BOND_BONDED) return
            val input''')
replace(W, '''            val order = if (known != null) listOf(known) + bonded.filter { it != known && wanted(it, toWatch) }
            else bonded.filter { wanted(it, toWatch) }''',
    '''            val order = if (last.isNotEmpty()) listOfNotNull(known)
            else bonded.filter { wanted(it, toWatch) }''')
replace(W, 'val reply = talk(device, data, true) ?: talk(device, data, false) ?: continue',
    'val reply = talk(device, data) ?: continue')
replace(W, 'private fun talk(device: BluetoothDevice, data: ByteArray, secure: Boolean): ByteArray?',
    'private fun talk(device: BluetoothDevice, data: ByteArray): ByteArray?')
replace(W, '''            sock = if (secure) device.createRfcommSocketToServiceRecord(SECURE)
            else device.createInsecureRfcommSocketToServiceRecord(OPEN)''',
    '''            sock = device.createRfcommSocketToServiceRecord(SECURE)''')
D = "lib/services/watch_link.dart"
replace(D, '''    on = value;
    _save();''', '''    on = value;
    if (!value) {
      _address = '';
      peer = '';
    }
    _save();''')
replace(D, '''    final args = call.arguments as Map?;
    final message = unpackLink(args?['data']);''',
    '''    final args = call.arguments as Map?;
    final incomingAddress = args?['address'];
    if (incomingAddress is! String || incomingAddress.isEmpty) return null;
    if (_address.isNotEmpty && incomingAddress != _address) return null;
    final message = unpackLink(args?['data']);''')

# Do not hand workout text to a voice that advertises network dependence.
V = K + "VoiceBridge.kt"
replace(V, '''        if (lang.isEmpty()) return "ok"
        return try {
            if (engine.isLanguageAvailable(Locale.forLanguageTag(lang)) >= TextToSpeech.LANG_AVAILABLE) "ok" else "noLang"
        } catch (_: Exception) {
            "noLang"
        }''',
    '''        return try {
            if (offlineVoice(engine, lang) != null) "ok" else "noLang"
        } catch (_: Exception) {
            "noLang"
        }''')
replace(V, '''    private fun speak(text: String, lang: String, id: String = "gymmane") {''',
    '''    private fun offlineVoice(engine: TextToSpeech, lang: String): android.speech.tts.Voice? {
        val locale = if (lang.isEmpty()) engine.voice?.locale ?: Locale.getDefault()
            else Locale.forLanguageTag(lang)
        val voices = engine.voices.orEmpty().filter {
            !it.isNetworkConnectionRequired && it.locale.language == locale.language
        }
        return voices.firstOrNull { it.locale == locale }
            ?: voices.firstOrNull()
    }

    private fun speak(text: String, lang: String, id: String = "gymmane") {''')
replace(V, '''            if (lang.isNotEmpty()) engine.setLanguage(Locale.forLanguageTag(lang))
            engine.setAudioAttributes(''',
    '''            val voice = offlineVoice(engine, lang)
            if (voice == null || engine.setVoice(voice) != TextToSpeech.SUCCESS) {
                if (id == testId) finish()
                return
            }
            engine.setAudioAttributes(''')

# Folder backup: only Android's local external-storage documents provider.
# Explicit export remains portable, unencrypted, and user initiated.
B = K + "BackupBridge.kt"
replace(B, '''        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(''',
    '''        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
            .putExtra(Intent.EXTRA_LOCAL_ONLY, true).addFlags(''')
replace(B, 'if (resultCode != Activity.RESULT_OK || uri == null) {',
    'if (resultCode != Activity.RESULT_OK || uri == null || !localTree(uri)) {')
replace(B, '''    private fun hasAccess(context: Context, uri: String?): Boolean {
        if (uri == null) return false
        val tree = Uri.parse(uri)
        return context.contentResolver.persistedUriPermissions.any { it.uri == tree && it.isWritePermission }
    }''',
    '''    private fun localTree(uri: Uri): Boolean =
        uri.scheme == "content" && uri.authority == "com.android.externalstorage.documents" &&
            DocumentsContract.isTreeUri(uri)

    private fun hasAccess(context: Context, uri: String?): Boolean {
        if (uri == null) return false
        val tree = Uri.parse(uri)
        if (!localTree(tree)) return false
        return context.contentResolver.persistedUriPermissions.any {
            it.uri == tree && it.isReadPermission && it.isWritePermission
        }
    }''')
replace(B, '''        val resolver = context.contentResolver
        val parentId = try {''',
    '''        if (!hasAccess(context, tree.toString())) return false
        val resolver = context.contentResolver
        val parentId = try {''')
replace(B, '''    private fun list(context: Context, tree: Uri, prefix: String): List<Pair<String, String>> {
        val parentId''',
    '''    private fun list(context: Context, tree: Uri, prefix: String): List<Pair<String, String>> {
        if (!hasAccess(context, tree.toString())) return emptyList()
        val parentId''')
# read() calls list(), which enforces the same restriction.
if PROFILE == 'sovereign':
    print('Applied Sovereign offline hardening (no INTERNET, content-only import, bonded RFCOMM, offline TTS, local-only folder backup).')
    sys.exit(0)

# Encrypt the primary JSON state at rest with a non-exportable Android
# Keystore AES-256 key and a fresh GCM nonce per write. Native writes run on
# a serial worker and commit synchronously; do not fall back to plaintext.
create(K + "PrivateStateBridge.kt", '''package com.gymmane.app

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

object PrivateStateBridge {
    private const val ALIAS = "gymmane_private_state_v1"
    private const val STORE = "gymmane_encrypted_state"
    private const val ENTRY = "state"
    private val worker = Executors.newSingleThreadExecutor()
    private val aad = "gymmane_v1".toByteArray(Charsets.UTF_8)

    fun attach(context: Context, channel: MethodChannel) {
        val app = context.applicationContext
        channel.setMethodCallHandler { call, result ->
            if (call.method != "load" && call.method != "save") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val value = if (call.method == "save") call.arguments as? String else null
            worker.execute {
                try {
                    val prefs = app.getSharedPreferences(STORE, Context.MODE_PRIVATE)
                    val current = prefs.getString(ENTRY, null)
                    if (call.method == "load") {
                        result.success(current?.let { decrypt(it) })
                    } else {
                        require(value != null)
                        val encrypted = encrypt(value, current != null)
                        check(prefs.edit().putString(ENTRY, encrypted).commit())
                        result.success(true)
                    }
                } catch (_: Exception) {
                    result.error("PRIVATE_STATE_FAILED", "Encrypted storage operation failed", null)
                }
            }
        }
    }

    private fun key(existing: Boolean): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        check(!existing) { "Existing ciphertext has no key" }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(256)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build()
        )
        return generator.generateKey()
    }

    private fun encrypt(value: String, existing: Boolean): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key(existing))
        cipher.updateAAD(aad)
        val iv = cipher.iv
        check(iv.size == 12)
        val body = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        return "v1:" + Base64.encodeToString(iv + body, Base64.NO_WRAP)
    }

    private fun decrypt(value: String): String {
        require(value.startsWith("v1:"))
        val bytes = Base64.decode(value.substring(3), Base64.NO_WRAP)
        require(bytes.size >= 28)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(true), GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
        cipher.updateAAD(aad)
        return String(cipher.doFinal(bytes.copyOfRange(12, bytes.size)), Charsets.UTF_8)
    }
}
''')
replace(K + "MainActivity.kt",
    '        HealthBridge.attach(this, MethodChannel(messenger, HealthBridge.CHANNEL))',
    '        PrivateStateBridge.attach(this, MethodChannel(messenger, "gymmane/private-state"))\n        HealthBridge.attach(this, MethodChannel(messenger, HealthBridge.CHANNEL))')

S = "lib/services/local_store.dart"
replace(S, "import 'package:flutter/foundation.dart';",
    "import 'package:flutter/foundation.dart';\nimport 'package:flutter/services.dart';")
replace(S, "import 'server/server_link.dart';", "import 'server/server_link.dart';\nimport 'host.dart';")
replace(S, '  SharedPreferences? _prefs;', '''  SharedPreferences? _prefs;
  static const _private = MethodChannel('gymmane/private-state');
  String? _androidRaw;''')
replace(S, '''    _prefs ??= await SharedPreferences.getInstance();
    if (kIsWeb) await ServerLink.instance.connect();''',
    '''    _prefs ??= await SharedPreferences.getInstance();
    if (onAndroid) {
      final legacy = _prefs!.getString(_key);
      var stored = await _private.invokeMethod<String>('load');
      if (stored == null && legacy != null) {
        final saved = await _private.invokeMethod<bool>('save', legacy);
        if (saved != true) throw StateError('Encrypted migration failed');
        stored = await _private.invokeMethod<String>('load');
        if (stored != legacy) throw StateError('Encrypted migration verification failed');
      }
      if (legacy != null && !await _prefs!.remove(_key)) {
        throw StateError('Plaintext migration cleanup failed');
      }
      _androidRaw = stored;
    }
    if (kIsWeb) await ServerLink.instance.connect();''')
replace(S, '      raw = _prefs?.getString(_key);', '      raw = onAndroid ? _androidRaw : _prefs?.getString(_key);')
replace(S, '      await _prefs?.setString(_key, text);',
    '''      if (onAndroid) {
        final saved = await _private.invokeMethod<bool>('save', text);
        if (saved != true) throw StateError('Encrypted save failed');
        _androidRaw = text;
      } else {
        await _prefs?.setString(_key, text);
      }''')

print("Applied audited-source hardening successfully.")
