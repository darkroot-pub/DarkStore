package com.darkstore.darkroot

import android.content.Context
import android.util.Base64
import android.util.Log
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import javax.crypto.KeyGenerator
import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Reads the login session left behind by the OLD native Kotlin DarkStore app.
 *
 * Because the Flutter app has the same package name and is signed with the same
 * keystore, Android installs it as an update and keeps the old app's data:
 *   - SharedPreferences "dark_store_pref"   (is_logged_in, user_uid, user_email, ...)
 *   - SharedPreferences "dark_store_secure" (AES-GCM encrypted auth tokens)
 *   - Android Keystore key "darkstore_secure_prefs_v1" (the key for the above)
 *
 * The format below mirrors the old SecureStore.kt exactly; do not change it.
 */
object LegacySession {
    private const val TAG = "LegacySession"
    private const val PREFS = "dark_store_pref"
    private const val SECURE_PREFS = "dark_store_secure"
    private const val KEY_ALIAS = "darkstore_secure_prefs_v1"
    private const val PREFIX = "enc1:"

    private fun decrypt(stored: String): String? {
        if (!stored.startsWith(PREFIX)) return null
        return try {
            val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            val key = ks.getKey(KEY_ALIAS, null) as? SecretKey
            if (key == null) {
                null
            } else {
                val raw = Base64.decode(stored.removePrefix(PREFIX), Base64.NO_WRAP)
                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, raw, 0, 12))
                String(cipher.doFinal(raw, 12, raw.size - 12), Charsets.UTF_8)
            }
        } catch (e: Exception) {
            Log.w(TAG, "Could not decrypt legacy value")
            null
        }
    }

    /** Same key alias + format as the old SecureStore.kt; creates the key when missing. */
    private fun encrypt(plain: String): String? {
        return try {
            val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            var key = ks.getKey(KEY_ALIAS, null) as? SecretKey
            if (key == null) {
                val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
                gen.init(
                    KeyGenParameterSpec.Builder(
                        KEY_ALIAS,
                        KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
                    )
                        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                        .setKeySize(256)
                        .build(),
                )
                key = gen.generateKey()
            }
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, key)
            val iv = cipher.iv
            val ct = cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
            PREFIX + Base64.encodeToString(iv + ct, Base64.NO_WRAP)
        } catch (e: Exception) {
            Log.w(TAG, "Could not encrypt session")
            null
        }
    }

    /**
     * Keeps the signed-in account the way the old Kotlin app did, so the login
     * survives anything that wipes Firebase's own cache (and is the ONE place
     * the app restores a login from).
     */
    fun save(ctx: Context, uid: String, email: String, name: String, refreshToken: String) {
        if (uid.isBlank() || refreshToken.isBlank()) return
        val enc = encrypt(refreshToken) ?: return
        ctx.getSharedPreferences(SECURE_PREFS, Context.MODE_PRIVATE).edit()
            .putString("auth_refresh_token", enc).apply()
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putBoolean("is_logged_in", true)
            .putString("user_uid", uid)
            .putString("user_email", email)
            .putString("user_name", name)
            .remove("auth_refresh_token") // never keep a plain copy
            .apply()
    }

    private fun secret(ctx: Context, name: String): String {
        val enc = ctx.getSharedPreferences(SECURE_PREFS, Context.MODE_PRIVATE).getString(name, null)
        if (enc != null) decrypt(enc)?.let { if (it.isNotBlank()) return it }
        // Very old versions kept the token in plain prefs.
        return ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(name, "") ?: ""
    }

    /** Returns null when the old app was never logged in (or was logged out). */
    fun read(ctx: Context): Map<String, Any?>? {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!p.getBoolean("is_logged_in", false)) return null
        val uid = p.getString("user_uid", "") ?: ""
        if (uid.isBlank() || uid == "guest_uid") return null
        return mapOf(
            "uid" to uid,
            "email" to (p.getString("user_email", "") ?: ""),
            "name" to (p.getString("user_name", "") ?: ""),
            "refreshToken" to secret(ctx, "auth_refresh_token"),
            "idToken" to secret(ctx, "auth_id_token"),
        )
    }

    /** Forget the old session after it has been migrated. */
    fun clear(ctx: Context) {
        ctx.getSharedPreferences(SECURE_PREFS, Context.MODE_PRIVATE).edit()
            .remove("auth_id_token").remove("auth_refresh_token").apply()
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .remove("auth_id_token").remove("auth_refresh_token")
            .remove("user_uid").remove("user_email").remove("user_name")
            .putBoolean("is_logged_in", false).apply()
    }
}
