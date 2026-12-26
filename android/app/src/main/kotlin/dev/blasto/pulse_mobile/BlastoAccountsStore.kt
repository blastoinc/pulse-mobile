package dev.blasto.pulse_mobile

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

object BlastoAccountsStore {
    const val key = "blasto_accounts_v1"
    const val permission = "dev.blasto.permission.SHARED_ACCOUNTS"
    private const val prefs = "blasto_accounts"
    private const val alias = "dev.blasto.shared.accounts"
    val packages = listOf(
        "dev.blasto.pulse_mobile",
        "dev.blasto.vibe_app",
        "dev.blasto.bots_app",
        "dev.blasto.command.center",
    )

    fun authority(packageName: String) = "$packageName.blasto_accounts"

    fun uri(packageName: String): Uri =
        Uri.parse("content://${authority(packageName)}/accounts")

    @Synchronized
    fun read(context: Context): String {
        val stored = context.getSharedPreferences(prefs, Context.MODE_PRIVATE)
            .getString(key, "") ?: ""
        if (stored.isEmpty()) return ""
        return decrypt(stored)
    }

    @Synchronized
    fun write(context: Context, value: String) {
        context.getSharedPreferences(prefs, Context.MODE_PRIVATE)
            .edit()
            .putString(key, encrypt(value))
            .apply()
    }

    fun merge(local: String, incoming: String): String {
        val left = parse(local)
        val right = parse(incoming)
        val accounts = linkedMapOf<String, JSONObject>()
        fun take(book: JSONObject) {
            val rows = book.optJSONArray("accounts") ?: JSONArray()
            for (i in 0 until rows.length()) {
                val row = rows.optJSONObject(i) ?: continue
                val id = row.optString("id")
                if (id.isEmpty()) continue
                val current = accounts[id]
                if (current == null ||
                    row.optString("expiresAt") >= current.optString("expiresAt")
                ) {
                    accounts[id] = row
                }
            }
        }
        take(left)
        take(right)
        val active = left.optString("activeAccountId").ifEmpty {
            right.optString("activeAccountId")
        }
        val kept = if (accounts.containsKey(active)) active else accounts.keys.firstOrNull() ?: ""
        val merged = JSONObject()
        merged.put("activeAccountId", kept)
        merged.put("accounts", JSONArray(accounts.values.toList()))
        return merged.toString()
    }

    fun sync(context: Context): String {
        var book = read(context)
        for (name in packages) {
            if (name == context.packageName) continue
            val peer = query(context, name) ?: continue
            book = merge(book, peer)
        }
        if (book.isNotEmpty()) write(context, book)
        return book
    }

    fun publish(context: Context, value: String) {
        write(context, value)
        for (name in packages) {
            if (name == context.packageName) continue
            try {
                val values = ContentValues()
                values.put("json", value)
                context.contentResolver.update(uri(name), values, null, null)
            } catch (_: Exception) {
                // A sibling that is not installed is ignored.
            }
        }
    }

    private fun query(context: Context, packageName: String): String? {
        return try {
            context.contentResolver.query(uri(packageName), arrayOf("json"), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) cursor.getString(0) else null
                }
        } catch (_: Exception) {
            null
        }
    }

    private fun parse(raw: String): JSONObject {
        if (raw.isBlank()) {
            return JSONObject().put("activeAccountId", "").put("accounts", JSONArray())
        }
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            JSONObject().put("activeAccountId", "").put("accounts", JSONArray())
        }
    }

    private fun secret(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = store.getKey(alias, null) as? SecretKey
        if (existing != null) return existing
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                alias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build(),
        )
        return generator.generateKey()
    }

    private fun encrypt(value: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secret())
        val packed = cipher.iv + cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(packed, Base64.NO_WRAP)
    }

    private fun decrypt(value: String): String {
        return try {
            val packed = Base64.decode(value, Base64.NO_WRAP)
            if (packed.size < 13) return ""
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(
                Cipher.DECRYPT_MODE,
                secret(),
                GCMParameterSpec(128, packed.copyOfRange(0, 12)),
            )
            String(cipher.doFinal(packed.copyOfRange(12, packed.size)), Charsets.UTF_8)
        } catch (_: Exception) {
            ""
        }
    }
}
