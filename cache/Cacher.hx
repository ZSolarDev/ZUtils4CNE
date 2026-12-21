package zutils.cache;

import funkin.backend.system.Logs;
import funkin.backend.utils.NativeAPI.ConsoleColor;
import funkin.backend.assets.ModsFolder;
import animate.FlxAnimateFrames;
import flixel.graphics.FlxGraphic;
import openfl.media.Sound;
import openfl.utils.Assets;
import openfl.display.BitmapData;
import lime.app.Promise;
import lime.app.Future;
import sys.FileSystem;
import haxe.io.Path;
import zutils.file.FileUtils;

using StringTools;

/**
 * The asset cacher caches assets inside of the manifest.
 * This leverages openfl's asset caching, in combination
 * with flixel's graphic caching, so any cached
 * assets will stay in memory until openfl's/fixel's cache
 * is cleared.
 * 
 * #### The Cacher will be effective in cases where you're loading sounds or images with flixel.
 * 
 * ---
 * 
 * ## How to use
 * 
 * You can use the Cacher as such:
 * ```
 * var cacher = new Cacher();
 * cacher.setManifestEntry('background', { assetPath: 'background.png', assetType: AssetType.IMAGE(false) });
 * cacher.setManifestEntry('music', { assetPath: 'music.mp3', assetType: AssetType.AUDIO });
 * cacher.startCacher();
 * ```
 * 
 * 
 * It also allows you to pass in a manifest directly:
 * ```
 * var cacher = new Cacher([
 *     'background' => { assetPath: 'background.png', assetType: AssetType.IMAGE(false) },
 *     'music' => { assetPath: 'music.mp3', assetType: AssetType.AUDIO }
 * ]);
 * cacher.startCacher();
 * ```
 * 
 * And if you want, you can also cache many assets asynchronously:
 * ```
 * var cacher = new Cacher();
 * cacher.setManifestEntry('background', { assetPath: 'background.png', assetType: AssetType.IMAGE(false) });
 * cacher.setManifestEntry('music', { assetPath: 'music.mp3', assetType: AssetType.AUDIO });
 * cacher.startCacherAsync().onComplete((res) -> trace(res)).onError((res) -> trace(res));
 * ```
 * 
 * ---
 * 
 * ### Immediate mode
 * 
 * You can also use immediate mode. This means that you can
 * cache singular assets quickly on the fly, without
 * loading them up and caching them in one go.
 * 
 * You can use it as such:
 * ```
 * var cacher = new Cacher(null, true);
 * cacher.allocateEntry({ assetPath: 'background.png', assetType: AssetType.IMAGE(false) });
 * cacher.allocateEntry({ assetPath: 'music.mp3', assetType: AssetType.AUDIO });
 * ```
 * 
 * @see `Cacher.immediateMode`
 */
class Cacher {
    /**
     * Whether or not this Cacher prints verbose prints.
     * Even if this is true, this will only work if Codename engine is launched with the --verbose flag.
     */
    public var verbose = false;

    /**
     * The manifest belonging to this Cacher.
     */
    private var manifest:Manifest = [];

    /**
     * Returns the manifest belonging to this Cacher.
     * @return `Manifest` - The manifest belonging to this Cacher.
     */
    public function getManifest():Manifest
        return manifest;

    /**
     * Sets the manifest belonging to this Cacher.
     * @param manifest - The manifest to set.
     */
    public function setManifest(manifest:Manifest) {
        this.manifest = manifest;
    }

    
    /**
     * Whether or not this Cacher is in immediate mode.
     * Immediate mode means that you can allocate/cache
     * assets on the fly instead of loading them up
     * and caching them in one go.
     * 
     * This can be useful in cases where you're
     * making a loading screen and need to load assets
     * progressively to avoid blocking the thread,
     * or maybe you just need to cache one thing quickly.
     * 
     * You can use it as such:
     * ```
     * var cacher = new Cacher(null, true);
     * var success = cacher.allocateEntry({assetPath: 'test.png', assetType: AssetType.IMAGE(false)});
     * if (success) {
     *     // do something
     * } else {
     *     trace('Failed to allocate entry!');
     * }
     * ```
     * 
     * @see `Cacher.allocateEntry`
     */
    private var immediateMode:Bool = false;

    /**
     * Gets whether or not this Cacher is in immediate mode.
     * @return Bool - Whether or not this Cacher is in immediate mode.
     */
    public function getImmediateMode():Bool
        return immediateMode;

    /**
     * Sets whether or not this Cacher is in immediate mode.
     * @param immediateMode - Whether or not this Cacher is in immediate mode.
     */
    public function setImmediateMode(immediateMode:Bool) {
        this.immediateMode = immediateMode;
    }

    /**
     * The queue of pending asynchronous jobs. One job
     * is run per call of `Cacher.update`.
     * 
     * @see `Cacher.update`
     */
    private var queue:Array<()->Void> = [];

    /**
     * Initializes this Cacher.
     * @param manifest - The manifest to cache. Can be null.
     */
    public function new(?manifest:Manifest, ?immediateMode:Bool = false) {
        if (manifest != null) this.manifest = manifest;
        this.immediateMode = immediateMode;
    }

    /**
     * Sets an entry in the manifest.
     * Only available outside of immediate mode.
     * @param entry - The entry to set.
     */
    public function setManifestEntry(id:String, entry:ManifestEntry) {
        if (immediateMode) {
            Logs.warn('Cannot set entry $id while inside of immediate mode. Did you mean to use "allocateEntry" instead?', ConsoleColor.YELLOW, 'Cacher');
            return;
        }

        for (i in 0...manifest.length) {
            if (manifest[i].id == id) {
                manifest[i] = {id: id, entry: entry};
                return;
            }
        }
        manifest.push({id: id, entry: entry});
    }

    /**
     * Removes an entry from the manifest.
     * Only available outside of immediate mode.
     * 
     * ### This will NOT uncache anything already cached by openfl/flixel!
     * For that, use `Cacher.clearCache` to clear the entire cache.
     * 
     * @see `Cacher.clearCache`
     * @param id - The id of the entry to remove.
     */
    public function removeManifestEntry(id:String) {
        if (immediateMode) {
            Logs.warn('Cannot remove entry "$id" while inside of immediate mode.', ConsoleColor.YELLOW, 'Cacher');
            return;
        }

        var index = -1;
        for (i in 0...manifest.length) {
            if (manifest[i].id == id) {
                index = i;
                break;
            }
        }

        if (index != -1) manifest = []; else {
            Logs.error('Tried to remove entry "$id" which does not exist in the manifest.', ConsoleColor.RED, 'Cacher');
        }
    }

    /**
     * Clears the manifest.
     * Only available outside of immediate mode.
     * 
     * ### This will NOT uncache anything already cached by openfl/flixel!
     * For that, use `Cacher.clearCache` to clear the entire cache.
     * 
     * @see `Cacher.clearCache`
     */
    public function clearManifest() {
        if (immediateMode) {
            Logs.warn('Cannot clear manifest while inside of immediate mode.', ConsoleColor.YELLOW, 'Cacher');
            return;
        }
        manifest.splice(0, manifest.length);
    }

    /**
     * Allocates an entry on the fly.
     * Only available inside of immediate mode.
     * 
     * @param entry - The entry to allocate.
     * @return `Bool` - If it succeeded in allocating the entry.
     */
    public function allocateEntry(entry:ManifestEntry):Bool {
        if (!immediateMode) {
            Logs.warn('Cannot allocate entry while outside of immediate mode. Did you mean to use "setManifestEntry" instead?',ConsoleColor.YELLOW, 'Cacher');
            return false;
        }
        return cache(entry);
    }

    /**
     * Allocates an entry asynchronously on the fly.
     * Only available inside of immediate mode.
     * 
     * Use it as such:
     * ```
     * cacher.allocateEntryAsync({ assetPath: 'background.png', assetType: AssetType.IMAGE(false) })
     *      .onComplete((success) -> trace('Successfully allocated entry!'))
     *      .onError((error) -> trace('Failed to allocate entry!'));
     * ```
     * 
     * @param entry - The entry to allocate.
     * @return `Future<Bool>` - If it succeeded in allocating the entry.
     */
    public function allocateEntryAsync(entry:ManifestEntry):Future<Bool> {
        var promise = new Promise<Bool>();

        if (!immediateMode) {
            Logs.warn('Cannot allocate entry while outside of immediate mode. Did you mean to use "setManifestEntry" instead?',ConsoleColor.YELLOW, 'Cacher');
            promise.error(false);
            return promise.future;
        }

        queue.push(() -> {
            var res = cache(entry);
            if (res)
                promise.complete(res);
            else
                promise.error(res);
        });

        return promise.future;
    }

    /**
     * Starts running this Cacher. This is for use after setting
     * entries in the manifest, or after providing a manifest.
     * Only available outside of immediate mode.
     * 
     * @param onProgress - The progress callback. (id, result(1 fail, 0 success), current, total)
     * @see `CacheResult`
     * @return `CacheResult` - The result of the cacher.
     */
    public function startCacher(?onProgress:(String, Int, Int, Int)->Void):Null<CacheResult> {
        if (onProgress == null) onProgress = noProgress;
        return cacheAll(onProgress);
    }

    private static function noProgress(id:String, result:Int, current:Int, total:Int) {}

    /**
     * Begins running this Cacher asynchronously.
     * 
     * Use it as such:
     * ```
     * cacher.startCacherAsync().onComplete((res) -> trace(res)).onError((res) -> trace(res));
     * ```
     * 
     * @param onProgress - The progress callback. (id, result(1 fail, 0 success), current, total)
     * @see `CacheResult`
     * @return `Future<Null<CacheResult>>` - The result of the cacher.
     */
    public function startCacherAsync(?onProgress:(String, Int, Int, Int)->Void):Future<Null<CacheResult>> {
        var progress = onProgress == null ? noProgress : onProgress;
        var promise = new Promise<Null<CacheResult>>();

        if (immediateMode) {
            Logs.warn('Cannot start cacher while inside of immediate mode. Did you mean to use a series of "allocateEntryAsync" calls instead?', ConsoleColor.YELLOW, 'Cacher');
            promise.complete(null);
            return promise.future;
        }

        var res:CacheResult = {
            successes: [],
            failures: []
        };
        var items = manifest.copy();
        var current = 0;

        if (items.length == 0)
            promise.complete(res);

        for (item in items) {
            queue.push(() -> {
                var result = cache(item.entry);
                current++;
                progress(item.id, result ? 0 : 1, current, items.length);
                if (result) {
                    res.successes.push(item.entry);
                    if (verbose)
                        Logs.verbose('Successfully cached "${item.id}"', ConsoleColor.LIGHTGRAY, 'Cacher');
                } else {
                    res.failures.push(item.entry);
                    if (verbose)
                        Logs.warn('Failed to cache "${item.id}"', ConsoleColor.YELLOW, 'Cacher');
                }
                if (current == items.length) {
                    if (verbose)
                        Logs.infos('Successfully cached ${res.successes.length}/${items.length} assets.', ConsoleColor.LIGHTGRAY, 'Cacher');
                    promise.complete(res);
                }
            });
        }

        return promise.future;
    }

    /**
     * Runs one pending asynchronous job (one asset). Call this
     * once per frame, for example from your state's `update`,
     * or `startCacherAsync` and `allocateEntryAsync` will never finish.
     */
    public function update() {
        if (queue.length > 0)
            queue.shift()();
    }

    /**
     * The internal call which caches all assets.
     * Only available outside of immediate mode.
     * 
     * @see `CacheResult`
     * @see `Cacher.startCacher`
     * @see `Cacher.startCacherAsync`
     * 
     * @return `Null<CacheResult>` - The result of the cacher.
     */
    private function cacheAll(onProgress:(String, Int, Int, Int)->Void):Null<CacheResult> {
        var res:CacheResult = {
            successes: [],
            failures: []
        };

        if (immediateMode) {
            Logs.warn('Cannot start cacher while inside of immediate mode. Did you mean to use a series of "allocateEntry" calls instead?', ConsoleColor.YELLOW, 'Cacher');
            return null;
        }
        var numSuccesses = 0;
        var numFailures = 0;

        for (item in manifest) {
            var id = item.id;
            var entry = item.entry;
            var result = cache(entry);
            if (result) {
                numSuccesses++;
                onProgress(id, 0, numSuccesses + numFailures, manifest.length);
                res.successes.push(entry);
                if (verbose)
                    Logs.verbose('Successfully cached "$id"', ConsoleColor.LIGHTGRAY, 'Cacher');
            } else {
                numFailures++;
                onProgress(id, 1, numSuccesses + numFailures, manifest.length);
                res.failures.push(entry);
                if (verbose)
                    Logs.warn('Failed to cache "$id"', ConsoleColor.YELLOW, 'Cacher');
            }
        }
        if (verbose)
            Logs.infos('Successfully cached $numSuccesses/${numSuccesses + numFailures} assets.', ConsoleColor.LIGHTGRAY, 'Cacher');
        
        return res;
    }

    // Finally rewritten..
    private function resolvePath(assetPath:String):Null<String> {
        var path = Path.normalize(assetPath);
        while (path.startsWith('./'))
            path = path.substr(2);

        // strip a leading "assets/" or "mods/<mod>/" so the rest can be tried against every root
        var stripped = path;
        if (stripped.startsWith('assets/'))
            stripped = stripped.substr(7);
        else if (stripped.startsWith('mods/'))
            stripped = stripped.split('/').slice(2).join('/');

        var candidates:Array<String> = [];
        function add(p:String) {
            p = Path.normalize(p);
            if (!candidates.contains(p))
                candidates.push(p);
        }

        add(path); // as given (full path)
        add(FileUtils.modsFolder + path); // mod-relative
        add(FileUtils.modsFolder + stripped); // mod-relative, prefix removed
        add('assets/' + stripped); // base game assets
        add(Paths.image(Path.withoutExtension(stripped))); // paths lookup, last resort

        for (candidate in candidates)
            if (FileSystem.exists(candidate) && !FileSystem.isDirectory(candidate))
                return candidate;

        Logs.warn('Asset "$assetPath" not found. Tried: ${candidates.join(", ")}', ConsoleColor.YELLOW, 'Cacher');
        return null;
    }

    private function toKey(assetPath:String):String {
        var key = Path.normalize(assetPath);
        while (key.startsWith('./'))
                key = key.substr(2);

        var modsFolder = FileUtils.modsFolder;
        if (modsFolder != '' && key.startsWith(modsFolder))
            key = key.substr(modsFolder.length);
        else if (key.startsWith('mods/'))
            key = key.split('/').slice(2).join('/');
        else if (key.startsWith('assets/'))
                key = key.substr(7);

        if (key.startsWith('images/'))
                key = key.substr(7);

        return Path.withoutExtension(key);
    }

    /**
     * The internal cache function.
     * @param entry - The entry to cache.
     * @return `Bool` - If it succeeded in caching the entry.
     */
    private function cache(entry:ManifestEntry):Bool {
        var res = false;

        // This code disgusts me. No I'm not going to rewrite it.
        var finalPath = resolvePath(entry.assetPath);
        if (finalPath == null)
            return false;

        switch (entry.assetType) {
            case AssetType.IMAGE(unique):
                var key = Path.withoutExtension(toKey(entry.assetPath));
                var frames = Paths.getFrames(key);
                if (frames == null) {
                    Logs.error('Failed to cache image "${key}".', ConsoleColor.RED, 'Cacher');
                    return res;
                }
                res = true;
            case AssetType.AUDIO:
                var sound = new FlxSound();
                sound.loadEmbedded(Sound.fromFile(finalPath));
                sound.destroy();
                res = true;
        }

        return res;
    }

    /**
     * Clears the global cache completely inside of flixel and openfl.
     * Graphics object will be removed and destroyed only if it shouldn't persist in the cache and its useCount is 0.
     */
    public static function clearCache() {
        FlxG.bitmap.clearCache();
        Assets.cache.clear();
    }
}
