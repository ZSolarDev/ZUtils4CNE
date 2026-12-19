package zutils.file;

import sys.io.File;
import haxe.io.Path;
import sys.FileSystem;
import funkin.backend.system.Logs;
import funkin.backend.assets.ModsFolder;
import funkin.backend.utils.NativeAPI.ConsoleColor;

using StringTools;

/**
 * File utilities, mainly to work with `FileData`.
 * 
 * @see `FileData`
 */
class FileUtils {
	/**
	 * The path of the current mod's folder, or `''` if it's null.
	 */
	public static var modsFolder(get, never):String;

	private static function get_modsFolder():String
		return ModsFolder.currentModFolder == null ? '' : 'mods/${ModsFolder.currentModFolder}/';

	/**
	 * Creates a new `FileData` from a path.
	 * 
	 * @param path - The path of the file.
	 * @param local - Whether this file is local to the current mods folder. `false`
	 * by default.
	 * @return `Null<FileData>` - The final result, or null if it failed.
	 */
	public static function create(path:String, ?local:Bool = false):Null<FileData> {
		var data = new FileData(path, local, false);
		var full = data.getPath(true);
		try {
			if (!FileSystem.exists(full)) {
				var dir = Path.directory(full);
				if (dir != '' && !FileSystem.exists(dir)) {
					var built = dir.startsWith('/') ? '/' : '';
					for (part in dir.split('/')) {
						if (part == '')
							continue;
						built = (built == '' || built == '/') ? built + part : '$built/$part';
						if (!FileSystem.exists(built))
							FileSystem.createDirectory(built);
					}
				}
				File.saveContent(full, '');
			}
		} catch (_) {
			Logs.error('Failed to create file at path "$full".', ConsoleColor.RED, 'FileUtils');
			return null;
		}
		return data;
	}

	/**
	 * Deletes a file that a `FileData` is pointing to.
	 * 
	 * @param fileData - The `FileData` to delete.
	 * @return `Bool` - If the operation was successful.
	 */
	public static function delete(fileData:FileData):Bool {
		if (fileData == null || fileData.validate() != '')
			return false;
		try {
			FileSystem.deleteFile(fileData.getPath(true));
		} catch (_) {
			Logs.error('Failed to delete file at path "${fileData.getPath(true)}".', ConsoleColor.RED, 'FileUtils');
			return false;
		}
		return true;
	}
}
