package com.iapersonal.propia

import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class SignedHttpResponseTest {
    @Test
    fun http409ConsentRevocationFailsClosed() {
        val error = assertThrows(IllegalStateException::class.java) {
            parseSignedHttpResponse(
                409,
                """{"error":"execution_consent_missing_or_revoked","status":"cancelled"}"""
            )
        }

        assertEquals("execution_consent_missing_or_revoked", error.message)
    }

    @Test
    fun successfulHttpResponseCanBeParsed() {
        val response = parseSignedHttpResponse(200, """{"updated":true,"status":"executing"}""")

        assertTrue(response.optBoolean("updated"))
        assertEquals("executing", response.optString("status"))
    }

    @Test
    fun localEffectIsSkippedWhenFinalServerTransitionIsRejected() {
        var executed = false
        var approved = false

        assertThrows(IllegalStateException::class.java) {
            executeAfterServerTransitions(
                approve = { approved = true },
                markExecuting = { throw IllegalStateException("execution_consent_missing_or_revoked") },
                execute = { executed = true }
            )
        }

        assertTrue(approved)
        assertFalse(executed)
    }

    @Test
    fun localEffectRunsOnlyAfterBothServerTransitionsSucceed() {
        val events = mutableListOf<String>()

        executeAfterServerTransitions(
            approve = { events += "approved" },
            markExecuting = { events += "executing" },
            execute = { events += "local-effect" }
        )

        assertEquals(listOf("approved", "executing", "local-effect"), events)
    }
}
