package com.trace.capture

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import java.security.MessageDigest
import java.util.UUID

/** One captured message waiting to be parsed and sent. `text` is decrypted only when read. */
data class OutboxItem(
  val id: String,
  val channel: String,
  val sender: String?,
  val packageName: String?,
  val text: String,
  val hash: String,
  val receivedAt: Long,
)

/**
 * The on-device queue of captured messages (old Outbox, ADR 0025). Text is
 * stored only encrypted (TextCipher). Statuses: ready (to send), sent,
 * dropped (the parser said it isn't a payment, or the server refused it).
 * Rows older than 30 days are deleted.
 */
class Outbox private constructor(context: Context) :
  SQLiteOpenHelper(context.applicationContext, "trace_capture.db", null, 1) {

  override fun onCreate(db: SQLiteDatabase) {
    db.execSQL(
      """
      create table outbox (
        id text primary key,
        channel text not null,
        sender text,
        package_name text,
        blob blob not null,
        hash text not null,
        received_at integer not null,
        status text not null,
        created_at integer not null
      )
      """.trimIndent(),
    )
    db.execSQL("create index outbox_status_idx on outbox (status, received_at)")
    db.execSQL("create index outbox_hash_idx on outbox (hash, created_at)")
  }

  override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit

  /**
   * Stores a message unless the same text arrived in the last 5 minutes (a
   * notification and its SMS, or a repost). Returns the new id, or null.
   */
  @Synchronized
  fun add(channel: String, sender: String?, packageName: String?, text: String, receivedAt: Long): String? {
    val hash = hashOf(text)
    val db = writableDatabase
    val now = System.currentTimeMillis()
    db.delete("outbox", "created_at < ?", arrayOf((now - RETENTION_MS).toString()))
    db.rawQuery("select 1 from outbox where hash = ? and created_at > ? limit 1", arrayOf(hash, (now - DEDUPE_MS).toString())).use {
      if (it.moveToFirst()) return null
    }
    val id = UUID.randomUUID().toString()
    db.insert(
      "outbox",
      null,
      ContentValues().apply {
        put("id", id)
        put("channel", channel)
        put("sender", sender)
        put("package_name", packageName)
        put("blob", TextCipher.encrypt(text.take(MAX_TEXT)))
        put("hash", hash)
        put("received_at", receivedAt)
        put("status", "ready")
        put("created_at", now)
      },
    )
    return id
  }

  @Synchronized
  fun ready(limit: Int): List<OutboxItem> {
    val out = ArrayList<OutboxItem>()
    readableDatabase.rawQuery(
      "select id, channel, sender, package_name, blob, hash, received_at from outbox where status = 'ready' order by received_at limit ?",
      arrayOf(limit.toString()),
    ).use { c ->
      while (c.moveToNext()) {
        val text = runCatching { TextCipher.decrypt(c.getBlob(4)) }.getOrNull() ?: continue
        out.add(OutboxItem(c.getString(0), c.getString(1), c.getString(2), c.getString(3), text, c.getString(5), c.getLong(6)))
      }
    }
    return out
  }

  @Synchronized
  fun mark(ids: List<String>, status: String) {
    if (ids.isEmpty()) return
    val db = writableDatabase
    db.beginTransaction()
    try {
      for (id in ids) db.update("outbox", ContentValues().apply { put("status", status) }, "id = ?", arrayOf(id))
      db.setTransactionSuccessful()
    } finally {
      db.endTransaction()
    }
  }

  @Synchronized
  fun count(status: String): Int =
    readableDatabase.rawQuery("select count(*) from outbox where status = ?", arrayOf(status)).use { if (it.moveToFirst()) it.getInt(0) else 0 }

  companion object {
    private const val RETENTION_MS = 30L * 24 * 60 * 60 * 1000
    private const val DEDUPE_MS = 5L * 60 * 1000
    private const val MAX_TEXT = 2000

    @Volatile private var instance: Outbox? = null

    fun get(context: Context): Outbox = instance ?: synchronized(this) { instance ?: Outbox(context).also { instance = it } }

    /** SHA-256 of the lower-cased, single-spaced text: the server drops repeats by it (the text never leaves). */
    fun hashOf(text: String): String {
      val normal = text.lowercase().replace(Regex("\\s+"), " ").trim()
      return MessageDigest.getInstance("SHA-256").digest(normal.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }
    }
  }
}
