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
		private var _tempFile:File; // new copies are written here first, then moved over _file
		private var _unusable:Boolean = false; // set once the copy fails, so it isn't tried again this run

		// pPath: where to keep the copy, relative to File.applicationStorageDirectory
		public function SwfCache(pPath:String) {
			_file = File.applicationStorageDirectory.resolvePath(pPath);
			_tempFile = _file.parent.resolvePath(_file.name + ".tmp");
			// A save whose last step (moving the temp file into place) failed - e.g. antivirus was holding the new file -
			// can leave no copy but a complete temp file, since moving over a file may remove it first; finish that move now.
			// (A failed write deletes its temp file, and if a crash still leaves a half-written one, it fails to load and gets deleted.)
			try {
				if(!_file.exists && _tempFile.exists) _tempFile.moveTo(_file);
			} catch(e) {}
		}

		// Whether there's a saved copy worth trying
		public function get available() : Boolean {
			if(_unusable) return false;
			try {
				return _file.exists;
			} catch(e) {}
			return false;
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

		// Written to a temp file first and then moved into place, so a crash mid-write can't leave a half-written copy
		// (if the move fails, the constructor finishes it next run)
		public function save(pBytes:ByteArray) : void {
			var tStream:FileStream = new FileStream();
			var tWritten:Boolean = false;
			try {
				_file.parent.createDirectory();
				tStream.open(_tempFile, FileMode.WRITE);
				tStream.writeBytes(pBytes, 0, pBytes.length);
				tStream.close();
				tWritten = true;
				_tempFile.moveTo(_file, true);
			}
			catch(e) {
				try { tStream.close(); } catch(e2) {}
				// A half-written temp file is useless (and shouldn't be moved into place next run); a complete one is kept
				if(!tWritten) {
					try { _tempFile.deleteFile(); } catch(e3) {}
				}
			}
		}

		// Stops using the copy for the rest of this run, but keeps it (for problems that may not last, like a failed read)
		public function skipThisRun() : void {
			_unusable = true;
		}

		// For a copy that's known to be broken: stops using it, and deletes it so the next successful load replaces it
		public function markUnusable() : void {
			_unusable = true;
			try {
				if(_file.exists) _file.deleteFile();
			} catch(e) {}
			// So the constructor can't move a leftover temp file into its place
			try {
				if(_tempFile.exists) _tempFile.deleteFile();
			} catch(e2) {}
		}
	}
}
