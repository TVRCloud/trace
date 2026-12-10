package com.trace.app.pending

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeFalse
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.security.ProviderException
import javax.crypto.AEADBadTagException

class PendingFileTest {
    @get:Rule val tmp = TemporaryFolder()

    /** IV (12 zero bytes) + the text; [fail] stands in for whatever the Keystore throws on decrypt. */
    private class FakeCipher(var key: Boolean = true, var fail: Exception? = null) : PendingCipher {
        override fun hasKey() = key
        override fun encrypt(plain: String) = ByteArray(12) + plain.toByteArray()
        override fun decrypt(blob: ByteArray): String {
            fail?.let { throw it }
            return String(blob, 12, blob.size - 12)
        }
    }

    private fun stored(cipher: FakeCipher): Pair<PendingFile, File> {
        val f = File(tmp.root, "pending_writes.bin")
        val list = PendingFile(f, cipher)
        list.save("""{"v":1,"items":[]}""")
        return list to f
    }

    @Test fun `reads back what it saved`() {
        val (list, _) = stored(FakeCipher())
        assertEquals("""{"v":1,"items":[]}""", list.load())
    }

    @Test fun `an IO error throws and keeps the file`() {
        val (list, f) = stored(FakeCipher())
        assertTrue(f.setReadable(false))
        assumeFalse("running as root: the file stays readable", f.canRead())
        try {
            list.load()
            throw AssertionError("expected an IOException")
        } catch (_: IOException) {
        } finally {
            f.setReadable(true)
        }
        assertTrue(f.exists())
    }

    @Test fun `a transient Keystore error throws and keeps the file`() {
        val cipher = FakeCipher(fail = ProviderException("keystore busy"))
        val (list, f) = stored(cipher)
        try {
            list.load()
            throw AssertionError("expected the Keystore error")
        } catch (_: ProviderException) {
        }
        assertTrue(f.exists())
        cipher.fail = null
        assertEquals("""{"v":1,"items":[]}""", list.load())
    }

    @Test fun `a bad tag on the key that exists deletes the file`() {
        val (list, f) = stored(FakeCipher(fail = AEADBadTagException("tag mismatch")))
        assertNull(list.load())
        assertFalse(f.exists())
    }

    @Test fun `a bad tag wrapped in another exception still deletes the file`() {
        val (list, f) = stored(FakeCipher(fail = IllegalStateException(AEADBadTagException("tag mismatch"))))
        assertNull(list.load())
        assertFalse(f.exists())
    }

    @Test fun `a key that is gone deletes the file without trying to decrypt`() {
        val cipher = FakeCipher(fail = ProviderException("would make a new key"))
        val (list, f) = stored(cipher)
        cipher.key = false
        assertNull(list.load())
        assertFalse(f.exists())
    }

    @Test fun `text that is not base64 deletes the file`() {
        val (list, f) = stored(FakeCipher())
        f.writeText("not base64 !!")
        assertNull(list.load())
        assertFalse(f.exists())
    }

    @Test fun `no file reads as no list`() {
        assertNull(PendingFile(File(tmp.root, "none.bin"), FakeCipher()).load())
    }
}
