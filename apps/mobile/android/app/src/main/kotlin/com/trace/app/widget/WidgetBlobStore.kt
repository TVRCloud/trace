package com.trace.app.widget

import android.content.Context

/**
 * One lock for every widget store and every compare-and-save on them, in the whole process: the app's binder thread,
 * the background refresh and the providers each build their own store objects, so a lock per object would exclude
 * nothing.
 */
object WidgetLock {
    val lock = Any()
}

/** Where the encrypted blob lives; a plain in-memory one in unit tests. */
interface BlobStore {
    fun get(): String?
    fun put(value: String)
    fun remove()
}

class PrefsBlobStore(context: Context, name: String = "widget_snapshot") : BlobStore {
    private val prefs = context.applicationContext.getSharedPreferences(name, Context.MODE_PRIVATE)
    override fun get(): String? = prefs.getString(KEY, null)
    override fun put(value: String) = prefs.edit().putString(KEY, value).apply()
    override fun remove() = prefs.edit().remove(KEY).apply()

    private companion object {
        const val KEY = "v"
    }
}
