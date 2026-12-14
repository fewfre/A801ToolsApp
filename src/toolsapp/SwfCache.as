package toolsapp
{
	import flash.filesystem.File;
	import flash.filesystem.FileMode;
	import flash.filesystem.FileStream;
	import flash.utils.ByteArray;

	// A saved copy of a downloaded SWF, used when it can't be downloaded (offline fallback).
	// All file errors are swallowed: a missing or broken copy just means there's nothing to fall back on.
	//
	// Package name is on purpose: classes here override same-named classes in the SWFs the app loads
	// (they load into child ApplicationDomains), so it must not match any package the tools use.
	public class SwfCache
	{
		// Storage
		private var _file:File;
		private var _unusable:Boolean = false; // set once the copy fails, so it isn't tried again this run

		// pPath: where to keep the copy, relative to File.applicationStorageDirectory
		public function SwfCache(pPath:String) {
			_file = File.applicationStorageDirectory.resolvePath(pPath);
		}

		// Whether there's a saved copy worth trying
		public function get available() : Boolean {
			return !_unusable && _file.exists;
		}

		// Returns null if there's no copy or it can't be read
		// (no try/finally with a return inside: ASC2 has produced broken bytecode for that shape before)
		public function read() : ByteArray {
			var tStream:FileStream = new FileStream();
			var tBytes:ByteArray = null;
			try {
				tStream.open(_file, FileMode.READ);
				tBytes = new ByteArray();
				tStream.readBytes(tBytes, 0, tStream.bytesAvailable);
			}
			catch(e) {
				tBytes = null;
			}
			try { tStream.close(); } catch(e2) {}
			return tBytes;
		}

		// Written straight over the old copy. A copy cut short (e.g. by a crash mid-write) fails to load, since tools.swf is
		// compressed, and then gets deleted like any other broken copy (markUnusable).
		public function save(pBytes:ByteArray) : void {
			var tStream:FileStream = new FileStream();
			try {
				_file.parent.createDirectory();
				tStream.open(_file, FileMode.WRITE);
				tStream.writeBytes(pBytes, 0, pBytes.length);
				tStream.close();
			}
			catch(e) {
				// Don't leave a half-written copy behind
				try { tStream.close(); } catch(e2) {}
				try { _file.deleteFile(); } catch(e3) {}
			}
		}

		// For a copy that's broken or can't be read: stops using it, and deletes it so the next successful load replaces it
		public function markUnusable() : void {
			_unusable = true;
			try {
				if(_file.exists) _file.deleteFile();
			} catch(e) {}
		}
	}
}
