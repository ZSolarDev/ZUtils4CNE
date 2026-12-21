package zutils.file;

import zutils.file.FileUtils;
import haxe.io.Bytes;
import sys.io.File;
import sys.FileSystem;
import haxe.io.Path;
import funkin.backend.system.Logs;
import funkin.backend.utils.NativeAPI.ConsoleColor;

using StringTools;

/**
 * ### Handles operations with *files*(not directories.)
 * 
 * ---
 * 
 * ## Path Resolution
 * 
 * To edit the path of a file, you can use the resolution API, as such:
 * 
 * ```haxe
 * fileData.begin().res('../').res('store').res('handle.png').end();
 * ```
 * 
 * Or if you want shorter/cleaner usage, you can either:
 * 
 * ```haxe
 * fileData.begin().res('../store/handle.png').end();
 * ```
 * 
 * Or alternatively:
 * 
 * ```haxe
 * fileData.begin().resMultiple(['../', 'store', 'handle.png']).end();
 * ```
 * 
 * If you want to create a new file with path resolution, you can use `fileData.createEnd()`:
 * 
 * ```haxe
 * fileData.begin().res('../data/info.txt').createEnd();
 * ```
 * 
 * ---
 * 
 * ## File Locality
 * 
 * If a file is local, it means that its path will always be set under
 * the folder of the currently enabled mod's folder. Use can use `fileData.setLocal()`
 * to set this property. You can also use `fileData.getLocal()` to get this property.
 * 
 * However, `fileData.setLocal(local)` will not acually update
 * the current path to be local, and you will have to resolve
 * an empty path to update the current path to be local, which
 * can be done like so:
 * 
 * ```haxe
 * fileData.begin().res('').end();
 * ```
 * 
 * ---
 * 
 * ## File Management
 * 
 * If you want to create or delete a file, go through the `FileUtils` API.
 * 
 * ```haxe
 * var fileData = FileUtils.create(path);
 * FileUtils.delete(fileData);
 * ```
 * 
 * @see `FileUtils`
 */
class FileData {
	private var isLocal:Bool = false;

	private var fullPath:String = '';

	private function setPath(newPath:String)
		fullPath = isLocal ? Path.join([FileUtils.modsFolder, Path.normalize(newPath)]) : Path.normalize(newPath);

	/**
	 * The extension of the file.
	 * Ex: "assets/data/config.json" -> "json"
	 */
	public var extension(get, never):String;

	private function get_extension():String
		return Path.extension(fullPath);

	/**
	 * The name of the file.
	 * Ex: "assets/data/config.json" -> "config"
	 */
	public var name(get, never):String;

	private function get_name():String
		return Path.withoutExtension(Path.withoutDirectory(fullPath));

	/**
	 * The parent directory of the file.
	 * Ex: "assets/data/config.json" -> "assets/data/"
	 */
	public var directory(get, never):String;

	private function get_directory():String
		return Path.addTrailingSlash(Path.directory(fullPath));

	/**
	 * Gets the path of this file.
	 * 
	 * @param ignoreLocal - Whether to return the full path disregarding
	 * file locality. `false` by default.
	 * @return `String` - The path.
	 */
	public function getPath(?ignoreLocal:Bool = false):String {
		if (!isLocal || ignoreLocal)
			return fullPath;
		var prefix = FileUtils.modsFolder;
        if (!fullPath.startsWith(prefix))
            return fullPath;
        var rel = fullPath.substr(prefix.length);
        return rel.startsWith('/') ? rel.substr(1) : rel;
	}

	/**
	 * Sets the locality of this `FileData`.
	 * 
	 * @param local - If this file is local.
	 */
	public function setLocal(local:Bool)
		isLocal = local;

	/**
	 * Gets the locality of this `FileData`.
	 * 
	 * @return `Bool` - If this file is local.
	 */
	public function getLocal():Bool
		return isLocal;

	// --------------- FILE PATH EDITING --------------- //
	private var editing:Bool = false;

	/**
	 * Begins editing the file path.
	 * 
	 * @return `FileData` - This own object, for chaining.
	 */
	public function begin():FileData {
		editing = true;
		return this;
	}

	/**
	 * Resolves a sub path of this file path, only valid
	 * during path editing.
	 * 
	 * @param subPath - The subpath to resolve.
	 * @return `FileData` - This own object, for chaining.
	 */
	public function res(subPath:String):FileData {
		if (!editing) {
			Logs.error('Failed to resolve subpath "${subPath}". File path editing is not valid in the current state of this FileData. Please call begin() before resolving, and end() when resolution is complete.',
				ConsoleColor.RED, 'FileData');
			return this;
		}
		setPath(Path.join([getPath(), subPath]));
		return this;
	}

	/**
	 * Resolves multiple sub paths of this file path, only valid
	 * during path editing.
	 * 
	 * @param subPaths - The subpaths to resolve.
	 * @return `FileData` - This own object, for chaining.
	 */
	public function resMultiple(subPaths:Array<String>):FileData {
		if (!editing) {
			Logs.error('Failed to resolve subpaths. File path editing is not valid in the current state of this FileData. Please call begin() before resolving, and end() when resolution is complete.',
				ConsoleColor.RED, 'FileData');
			return this;
		}
		for (sub in subPaths)
			res(sub);
		return this;
	}

	/**
	 * Completes editing the file path. Throws if the current path is not valid.
	 * 
	 * @return `FileData` - This own object, for chaining.
	 */
	public function end():FileData {
		editing = false;
		validate(true);
		return this;
	}

	/**
	 * Completes editing the file path. Throws if the current path is not valid,
	 * but tries to create the file and its parent directories if it doesn't exist yet.
	 * This means it can only throw if the path is a directory or if the file failed to create.
	 * 
	 * @return `FileData` - This own object, for chaining.
	 */
	public function createEnd():FileData {
		editing = false;
		if (FileUtils.create(fullPath, false) == null)
			throw 'Failed to create file at path "$fullPath".';
		validate(true);
		return this;
	}

	// --------------- FILE MANAGEMENT --------------- //

	/**
	 * Returns whether this is a valid, existing file.
	 * 
	 * @param hardValidate - Whether to throw on validation failure.
	 * @return `String` - The failure message, or an empty string if validation succeeded.
	 */
	public function validate(hardValidate:Bool = false):String {
		var failure = !FileSystem.exists(fullPath) ? 'File does not exist.' : FileSystem.isDirectory(fullPath) ? 'File is a directory.' : '';
		if (hardValidate && failure != '')
			throw 'Failed to validate path "$fullPath". $failure';
		return failure;
	}

	/**
	 * Returns the contents of this file as a `String`.
	 * 
	 * @return `Null<String>` - The content of the file, or null if it failed to read. Error
	 * messages are printed in console.
	 */
	public function readString():Null<String> {
		if (editing) {
			Logs.error('Failed to read string from file, as the path is still marked as resolving. Please complete resolution, or mark resolution completion by calling end().',
				ConsoleColor.RED, 'FileData');
			return null;
		}

		var error = validate();
		if (error != '') {
			Logs.error('Failed to read string from file, as it is not in a valid state. $error', ConsoleColor.RED, 'FileData');
			return null;
		}

		return File.getContent(fullPath);
	}

	/**
	 * Returns the contents of this file as a `Bytes`.
	 * 
	 * @return `Null<Bytes>` - The content of the file, or null if it failed to read. Error
	 * messages are printed in console.
	 */
	public function readBytes():Null<Bytes> {
		if (editing) {
			Logs.error('Failed to read bytes from file, as the path is still marked as resolving. Please complete resolution, or mark resolution completion by calling end().',
				ConsoleColor.RED, 'FileData');
			return null;
		}

		var error = validate();
		if (error != '') {
			Logs.error('Failed to read bytes from file, as it is not in a valid state. $error', ConsoleColor.RED, 'FileData');
			return null;
		}

		return File.getBytes(fullPath);
	}

	/**
	 * Sets the string data of the file.
	 * 
	 * @param data - The data to set the file to.
	 * @return `Bool` - Whether the operation succeeded or not.
	 */
	public function setString(data:String):Bool {
		if (editing) {
			Logs.error('Failed to save string to file, as the path is still marked as resolving. Please complete resolution, or mark resolution completion by calling end().',
				ConsoleColor.RED, 'FileData');
			return false;
		}

		var error = validate();
		if (error != '') {
			Logs.error('Failed to save string to file, as it is not in a valid state. $error', ConsoleColor.RED, 'FileData');
			return false;
		}

		File.saveContent(fullPath, data);
		return true;
	}

	/**
	 * Sets the `Bytes` data of the file.
	 * 
	 * @param data - The data to set the file to.
	 * @return `Bool` - Whether the operation succeeded or not.
	 */
	public function setBytes(data:Bytes):Bool {
		if (editing) {
			Logs.error('Failed to save bytes to file, as the path is still marked as resolving. Please complete resolution, or mark resolution completion by calling end().',
				ConsoleColor.RED, 'FileData');
			return false;
		}

		var error = validate();
		if (error != '') {
			Logs.error('Failed to save bytes to file, as it is not in a valid state. $error', ConsoleColor.RED, 'FileData');
			return false;
		}

		File.saveBytes(fullPath, data);
		return true;
	}

	/**
	 * Constructs a new `FileData`.
	 * 
	 * @param path - The path to the file.
	 * @param local - Whether this `FileData` is local to the current mods folder.
	 * `false` by default.
	 * @param validatePath - Whether to validate the path passed in. `true` by default.
	 */
	public function new(path:String, ?local:Bool = false, ?validatePath:Bool = true) {
		setLocal(local);
		setPath(path);

		if (!validatePath)
			return;
		var error = validate();
		if (error != '')
			Logs.error('Failed to validate FileData with ${(local ? 'local ' : '')}path "$path". $error', ConsoleColor.RED, 'FileData');
	}
}
