package app.trace.money.update

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class UpdateHostApiImpl(private val context: Context) : UpdateHostApi {
    override suspend fun canInstallPackages(): Boolean = UpdateInstaller.canInstall(context)

    override fun openInstallPermissionSettings() = UpdateInstaller.openPermissionSettings(context)

    override suspend fun prepareUpdateFile(): String = withContext(Dispatchers.IO) { UpdateInstaller.prepareFile(context) }

    override suspend fun installUpdate(path: String) = withContext(Dispatchers.IO) { UpdateInstaller.install(context, path) }

    override suspend fun clearUpdateFiles(): Long = withContext(Dispatchers.IO) { UpdateInstaller.clear(context).toLong() }

    override suspend fun takeInstallError(): String? = withContext(Dispatchers.IO) { UpdateInstaller.takeError(context) }
}
