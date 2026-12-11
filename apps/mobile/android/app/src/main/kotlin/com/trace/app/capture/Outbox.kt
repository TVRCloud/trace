package com.trace.app.capture

import android.content.Context
import androidx.room.ColumnInfo
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Index
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Update
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase

object OutboxStatus {
    /** Notification waiting (5 min) for a matching SMS. */
    const val HELD = "held"

    /** Ready to upload; waiting for network / the worker. */
    const val READY = "ready"

    /** Server acknowledged it (2xx). Text wiped. */
    const val ACKED = "acked"

    /** Notification superseded by a matching SMS; never uploaded. Text wiped. */
    const val MERGED_INTO_SMS = "merged_into_sms"

    /** Server rejected it with a 4xx; not retried. */
    const val FAILED = "failed"
}

/**
 * One captured message. `encryptedText` is AES-GCM ciphertext (Keystore key).
 * It is set to null as soon as the server acks the row or it is merged, so what
 * stays behind is only the status log, with two exceptions that never leave the
 * phone: a row the server queued for Review keeps its text until the person
 * resolves or discards it (30 days at most), and a row no parser format matched
 * (`unmatched`) keeps it in the on-device unmatched log (90 days, 200 rows).
 */
@Entity(
    tableName = "outbox",
    indices = [Index("status"), Index("receivedAt"), Index("textHash")],
)
data class OutboxRow(
    @PrimaryKey val id: String,
    val channel: String,
    val sender: String,
    val packageName: String?,
    val encryptedText: ByteArray?,
    /** sha256 of the normalized text; used only to drop repeated notification posts. */
    val textHash: String,
    val receivedAt: Long,
    val holdUntil: Long?,
    val amountPaise: Long?,
    val last4: String?,
    val direction: String?,
    /** Comma-separated channels merged into this upload ("notification"). */
    val alsoSeenIn: String?,
    val status: String,
    val serverStatus: String?,
    val serverReason: String?,
    val transactionId: String?,
    val captureId: String?,
    val attempts: Int,
    val nextAttemptAt: Long?,
    val ackedAt: Long?,
    val mergedInto: String?,
    val createdAt: Long,
    /** The parser found no format for this message: it stays in the unmatched log. */
    @ColumnInfo(defaultValue = "0") val unmatched: Boolean = false,
) {
    // ByteArray field: identity-based equals is fine for Room; keep the
    // compiler's data-class warning away with explicit overrides.
    override fun equals(other: Any?): Boolean = other is OutboxRow && other.id == id && other.status == status
    override fun hashCode(): Int = id.hashCode()
}

/** Storage seam: Room on device, an in-memory map in JVM tests. */
interface OutboxStore {
    fun insert(row: OutboxRow)
    fun update(row: OutboxRow)
    fun get(id: String): OutboxRow?
    fun byStatus(status: String): List<OutboxRow>
    fun recent(limit: Int): List<OutboxRow>
    fun countByStatuses(statuses: List<String>): Int
    fun existsSince(textHash: String, since: Long): Boolean
    fun deleteFinishedBefore(before: Long, unmatchedBefore: Long): Int
    /** Unmatched rows that still hold their text, newest message first. */
    fun unmatchedWithText(limit: Int, since: Long): List<OutboxRow>
    /** Keeps the newest [keep] unmatched rows; the older ones lose their text and leave the log. */
    fun trimUnmatched(keep: Int): Int
    /** Empties the unmatched log: text wiped, rows stay as plain status entries. */
    fun clearUnmatched(): Int
    fun wipeFailedTextBefore(before: Long): Int
    /** Rows the server queued for Review that still hold their text and know their capture id, oldest first. */
    fun keptForReview(): List<OutboxRow>
    fun deleteAll(): Int
}

@Dao
interface OutboxDao : OutboxStore {
    @Insert(onConflict = OnConflictStrategy.ABORT)
    override fun insert(row: OutboxRow)

    @Update
    override fun update(row: OutboxRow)

    @Query("SELECT * FROM outbox WHERE id = :id")
    override fun get(id: String): OutboxRow?

    @Query("SELECT * FROM outbox WHERE status = :status ORDER BY receivedAt ASC, createdAt ASC")
    override fun byStatus(status: String): List<OutboxRow>

    @Query("SELECT * FROM outbox ORDER BY createdAt DESC LIMIT :limit")
    override fun recent(limit: Int): List<OutboxRow>

    @Query("SELECT COUNT(*) FROM outbox WHERE status IN (:statuses)")
    override fun countByStatuses(statuses: List<String>): Int

    @Query("SELECT EXISTS(SELECT 1 FROM outbox WHERE textHash = :textHash AND receivedAt >= :since)")
    override fun existsSince(textHash: String, since: Long): Boolean

    @Query(
        "DELETE FROM outbox WHERE status IN ('acked','merged_into_sms','failed') AND " +
            "((unmatched = 0 AND createdAt < :before) OR (unmatched = 1 AND createdAt < :unmatchedBefore))",
    )
    override fun deleteFinishedBefore(before: Long, unmatchedBefore: Long): Int

    @Query("SELECT * FROM outbox WHERE unmatched = 1 AND encryptedText IS NOT NULL AND createdAt >= :since ORDER BY receivedAt DESC LIMIT :limit")
    override fun unmatchedWithText(limit: Int, since: Long): List<OutboxRow>

    @Query(
        "UPDATE outbox SET unmatched = 0, encryptedText = NULL WHERE unmatched = 1 AND id NOT IN " +
            "(SELECT id FROM outbox WHERE unmatched = 1 ORDER BY receivedAt DESC LIMIT :keep)",
    )
    override fun trimUnmatched(keep: Int): Int

    @Query("UPDATE outbox SET unmatched = 0, encryptedText = NULL WHERE unmatched = 1")
    override fun clearUnmatched(): Int

    @Query("UPDATE outbox SET encryptedText = NULL WHERE status = 'failed' AND encryptedText IS NOT NULL AND createdAt < :before")
    override fun wipeFailedTextBefore(before: Long): Int

    @Query(
        "SELECT * FROM outbox WHERE status = 'acked' AND serverStatus = 'queued' AND captureId IS NOT NULL " +
            "AND encryptedText IS NOT NULL ORDER BY receivedAt ASC, createdAt ASC",
    )
    override fun keptForReview(): List<OutboxRow>

    @Query("DELETE FROM outbox")
    override fun deleteAll(): Int
}

/** Version 2 adds the unmatched flag (the on-device unmatched log). Existing rows keep everything and get 0. */
val MIGRATION_1_2 = object : Migration(1, 2) {
    override fun migrate(db: SupportSQLiteDatabase) {
        db.execSQL("ALTER TABLE outbox ADD COLUMN unmatched INTEGER NOT NULL DEFAULT 0")
    }
}

@Database(entities = [OutboxRow::class], version = 2, exportSchema = false)
abstract class OutboxDatabase : RoomDatabase() {
    abstract fun outbox(): OutboxDao

    companion object {
        @Volatile private var instance: OutboxDatabase? = null

        fun get(context: Context): OutboxDatabase =
            instance ?: synchronized(this) {
                instance ?: Room.databaseBuilder(context.applicationContext, OutboxDatabase::class.java, "capture_outbox.db")
                    .addMigrations(MIGRATION_1_2)
                    .build()
                    .also { instance = it }
            }
    }
}
