package ext
{
	import flash.events.PermissionEvent;
	import flash.filesystem.*;
	import flash.media.CameraRoll;
	import flash.permissions.PermissionStatus;
	
	/**
	 * @deprecated The original purpose of this class was providing access to these AIR classes from a child swf,
	 * since a swf with the same class would be overwritten with this version's return values. However, a better way
	 * to do this is to simply use `hasDefinition`/`getDefinition` in the child swf, since they're accessible that way.
	 * Leaving this in (likely forever) for backwards compatibility, but it should not be used in new code.
	 */
	public class ParentAppSystem
	{
		// Prevent garbage collection, since this class is used in child swf, not this swf
		public static function start() : String {
			return "start";
		}
		
		public static function getCameraRollClass() : Class {
			return CameraRoll;
		}
		
		public static function getFileClass() : Class {
			return File;
		}
		
		public static function getFileStreamClass() : Class {
			return FileStream;
		}
		
		public static function getPermissionStatusClass() : Class {
			return PermissionStatus;
		}
		
		public static function getPermissionEventClass() : Class {
			return PermissionEvent;
		}
	}
}
