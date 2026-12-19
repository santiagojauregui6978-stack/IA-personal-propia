package com.iapersonal.propia

import android.util.Base64
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.Signature

/**
 * Firma solicitudes del dispositivo usando la clave no exportable de Android Keystore.
 * No realiza conexiones de red ni ejecuta órdenes.
 */
internal object DeviceRequestSigner {
    private const val KEY_ALIAS = "ia_personal_device_signing_v1"
    private val random = SecureRandom()

    data class SignedHeaders(
        val deviceId: String,
        val timestamp: String,
        val nonce: String,
        val signature: String
    )

    fun sign(
        deviceId: String,
        method: String,
        pathAndQuery: String,
        timestampSeconds: Long,
        body: ByteArray
    ): SignedHeaders {
        require(deviceId.matches(Regex("^[0-9a-fA-F-]{36}$"))) { "invalid_device_id" }
        require(method.matches(Regex("^[A-Z]{3,10}$"))) { "invalid_method" }
        require(pathAndQuery.startsWith("/") && !pathAndQuery.contains('#') &&
            !pathAndQuery.contains('\n') && !pathAndQuery.contains('\r')) {
            "invalid_path"
        }
        require(timestampSeconds > 0) { "invalid_timestamp" }

        val nonceBytes = ByteArray(32).also(random::nextBytes)
        val nonce = base64Url(nonceBytes)
        val timestamp = timestampSeconds.toString()
        val bodyHash = sha256(body).toHexLower()
        val canonical = listOf(
            "IA-DEVICE-V1",
            method,
            pathAndQuery,
            timestamp,
            nonce,
            bodyHash
        ).joinToString("\n")

        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        check(keyStore.containsAlias(KEY_ALIAS)) { "device_key_not_found" }
        val privateKey = keyStore.getKey(KEY_ALIAS, null) as? java.security.PrivateKey
            ?: error("device_private_key_unavailable")

        val signer = Signature.getInstance("SHA256withECDSA")
        signer.initSign(privateKey)
        signer.update(canonical.toByteArray(Charsets.UTF_8))
        val derSignature = signer.sign()
        val rawSignature = derEcdsaToRaw(derSignature)

        return SignedHeaders(
            deviceId = deviceId,
            timestamp = timestamp,
            nonce = nonce,
            signature = base64Url(rawSignature)
        )
    }

    private fun derEcdsaToRaw(der: ByteArray): ByteArray {
        var offset = 0
        require(readByte(der, offset++) == 0x30) { "invalid_der_sequence" }
        val sequenceLength = readDerLength(der, offset).also { offset = it.second }.first
        require(sequenceLength == der.size - offset) { "invalid_der_length" }

        require(readByte(der, offset++) == 0x02) { "invalid_der_r" }
        val rLength = readDerLength(der, offset).also { offset = it.second }.first
        require(rLength in 1..33 && offset + rLength <= der.size) { "invalid_der_r_length" }
        val r = der.copyOfRange(offset, offset + rLength)
        offset += rLength

        require(readByte(der, offset++) == 0x02) { "invalid_der_s" }
        val sLength = readDerLength(der, offset).also { offset = it.second }.first
        require(sLength in 1..33 && offset + sLength == der.size) { "invalid_der_s_length" }
        val s = der.copyOfRange(offset, offset + sLength)

        return scalarTo32(r) + scalarTo32(s)
    }

    private fun scalarTo32(value: ByteArray): ByteArray {
        var first = 0
        while (first < value.size - 1 && value[first] == 0.toByte()) first++
        val normalized = value.copyOfRange(first, value.size)
        require(normalized.size <= 32) { "ecdsa_scalar_too_large" }
        return ByteArray(32 - normalized.size) + normalized
    }

    private fun readDerLength(data: ByteArray, start: Int): Pair<Int, Int> {
        val first = readByte(data, start)
        if (first < 0x80) return first to (start + 1)
        val count = first and 0x7f
        require(count in 1..2 && start + 1 + count <= data.size) { "invalid_der_length" }
        var length = 0
        for (i in 0 until count) length = (length shl 8) or readByte(data, start + 1 + i)
        require(length >= 0x80) { "non_canonical_der_length" }
        return length to (start + 1 + count)
    }

    private fun readByte(data: ByteArray, index: Int): Int {
        require(index in data.indices) { "truncated_der_signature" }
        return data[index].toInt() and 0xff
    }

    private fun sha256(bytes: ByteArray): ByteArray =
        MessageDigest.getInstance("SHA-256").digest(bytes)

    private fun base64Url(bytes: ByteArray): String =
        Base64.encodeToString(bytes, Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING)

    private fun ByteArray.toHexLower(): String =
        joinToString("") { "%02x".format(it.toInt() and 0xff) }
}
