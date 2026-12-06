package com.example.kp_sk_app

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentProviderOperation
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.BaseColumns
import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

class CalendarFileProvider : FileProvider()

internal class CalendarExport(private val activity: Activity) {
    companion object {
        const val PERMISSION_REQUEST = 7451
        private val permissions = arrayOf(
            Manifest.permission.READ_CALENDAR,
            Manifest.permission.WRITE_CALENDAR,
        )
    }

    private var pendingPermission: MethodChannel.Result? = null

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "compose" -> result.success(compose(event(call.arguments)))
                "calendars" -> requestCalendars(result)
                "addAll" -> {
                    val id = call.argument<String>("calendarId")?.toLongOrNull() ?: error("No calendar")
                    val events = call.argument<List<Any?>>("events")?.map(::event)
                        ?.takeIf { it.isNotEmpty() } ?: error("No events")
                    runInBackground(result) { addAll(id, events) }
                }
                "shareFile" -> result.success(shareFile(call.arguments as String))
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            fail(result)
        }
    }

    private fun compose(event: ExportEvent): Boolean = try {
        activity.startActivity(
            Intent(Intent.ACTION_INSERT, Events.CONTENT_URI)
                .putExtra(Events.TITLE, event.title)
                .putExtra(Events.DESCRIPTION, event.description)
                .putExtra(Events.EVENT_LOCATION, event.location)
                .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, event.start)
                .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, event.end),
        )
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    private fun hasPermissions() =
        permissions.all { activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }

    private fun requestCalendars(result: MethodChannel.Result) {
        if (hasPermissions()) {
            return runInBackground(result, ::calendars)
        }
        check(pendingPermission == null)
        pendingPermission = result
        activity.requestPermissions(permissions, PERMISSION_REQUEST)
    }

    fun finishPermissionRequest() {
        val result = pendingPermission ?: return
        pendingPermission = null
        if (hasPermissions()) {
            runInBackground(result, ::calendars)
        } else {
            result.success(emptyList<Any>())
        }
    }

    // Only calendar names and write access are queried. No existing events are read.
    private fun calendars(): List<Map<String, String>> {
        val columns = arrayOf(
            BaseColumns._ID,
            Calendars.CALENDAR_DISPLAY_NAME,
            Calendars.ACCOUNT_NAME,
        )
        return activity.contentResolver.query(
            Calendars.CONTENT_URI,
            columns,
            "${Calendars.CALENDAR_ACCESS_LEVEL} >= ? AND ${Calendars.VISIBLE} = ?",
            arrayOf(Calendars.CAL_ACCESS_CONTRIBUTOR.toString(), "1"),
            "${Calendars.CALENDAR_DISPLAY_NAME} ASC",
        )?.use { cursor ->
            buildList {
                while (cursor.moveToNext()) {
                    val id = cursor.getLong(0).toString()
                    val name = cursor.getString(1)?.takeUnless(String::isBlank) ?: id
                    val account = cursor.getString(2)
                    add(mapOf("id" to id, "label" to if (account.isNullOrBlank() ||
                        account == name) name else "$name · $account"))
                }
            }
        } ?: emptyList()
    }

    private fun addAll(id: Long, events: List<ExportEvent>): Int {
        check(hasPermissions())
        check(calendars().any { it["id"] == id.toString() })
        // Keep a single provider batch; a huge payload instead uses the .ics fallback.
        check(events.size <= 750 && events.sumOf {
            320L + 2L * (it.title.length + it.description.length + it.location.length)
        } <= 480_000L)
        val operations = ArrayList(events.map { event ->
            ContentProviderOperation.newInsert(Events.CONTENT_URI)
                .withValue(Events.CALENDAR_ID, id)
                .withValue(Events.TITLE, event.title)
                .withValue(Events.DESCRIPTION, event.description)
                .withValue(Events.EVENT_LOCATION, event.location)
                .withValue(Events.DTSTART, event.start)
                .withValue(Events.DTEND, event.end)
                .withValue(Events.EVENT_TIMEZONE, "UTC")
                .build()
        })
        return try {
            activity.contentResolver.applyBatch(CalendarContract.AUTHORITY, operations).size
        } catch (_: Exception) {
            throw CalendarWriteUncertain()
        }
    }

    private fun shareFile(contents: String): Boolean {
        val root = File(activity.cacheDir, "calendar_exports").apply { mkdirs() }
        // Exports are public programme data; delete abandoned temporary files.
        val cutoff = System.currentTimeMillis() - 172_800_000L
        root.listFiles()?.filter { it.lastModified() < cutoff }?.forEach { old ->
            File(old, "knudepunkt-programme.ics").delete()
            old.delete()
        }
        val directory = File(root, UUID.randomUUID().toString()).apply { mkdir() }
        val file = File(directory, "knudepunkt-programme.ics").apply { writeText(contents) }
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.calendar", file)
        val intent = Intent(Intent.ACTION_SEND)
            .setType("text/calendar")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        intent.clipData = ClipData.newRawUri("knudepunkt-programme.ics", uri)
        activity.startActivity(Intent.createChooser(intent, null))
        return true
    }

    private fun runInBackground(result: MethodChannel.Result, block: () -> Any) {
        Thread {
            try {
                result.success(block())
            } catch (_: CalendarWriteUncertain) {
                result.error("calendar_write_uncertain", "Calendar could not confirm all writes.", null)
            } catch (_: Exception) {
                fail(result)
            }
        }.start()
    }

    private fun fail(result: MethodChannel.Result) {
        result.error("calendar_export", "Could not export the programme.", null)
    }

    private fun event(value: Any?): ExportEvent {
        val values = value as Map<*, *>
        val start = (values["start"] as Number).toLong()
        val end = (values["end"] as Number).toLong()
        require(end > start)
        return ExportEvent(
            values["title"] as String,
            values["description"] as String,
            values["location"] as String,
            start,
            end,
        )
    }

    private class CalendarWriteUncertain : Exception()

    private data class ExportEvent(
        val title: String,
        val description: String,
        val location: String,
        val start: Long,
        val end: Long,
    )
}
