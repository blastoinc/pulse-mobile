package dev.blasto.pulse_mobile

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri

class BlastoAccountsProvider : ContentProvider() {
    override fun onCreate(): Boolean = true

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor {
        val cursor = MatrixCursor(arrayOf("json"))
        cursor.addRow(arrayOf(BlastoAccountsStore.read(context!!)))
        return cursor
    }

    override fun getType(uri: Uri): String = "vnd.android.cursor.item/vnd.blasto.accounts"

    override fun insert(uri: Uri, values: ContentValues?): Uri {
        update(uri, values, null, null)
        return uri
    }

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int {
        BlastoAccountsStore.write(context!!, "")
        return 1
    }

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int {
        val json = values?.getAsString("json") ?: return 0
        val merged = BlastoAccountsStore.merge(BlastoAccountsStore.read(context!!), json)
        BlastoAccountsStore.write(context!!, merged)
        return 1
    }
}
