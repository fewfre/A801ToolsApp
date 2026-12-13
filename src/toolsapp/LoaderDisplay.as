package toolsapp
{
	import flash.display.Sprite;
	import flash.display.Bitmap;
	import flash.text.TextField;
	import flash.text.TextFormat;
	import flash.text.TextFieldAutoSize;
	import flash.events.Event;

	public class LoaderDisplay extends Sprite
	{
		private var _loadingSpinner : Sprite;
		
		public function LoaderDisplay(pX:Number, pY:Number, pIconAsset:Class) {
			super();
			
			// Separate sprite from gear, since we want it to rotate around center
			_loadingSpinner = addChild(new Sprite()) as Sprite;
			_loadingSpinner.x = pX;
			_loadingSpinner.y = pY;
			
			var tGear:Bitmap = _loadingSpinner.addChild(new pIconAsset()) as Bitmap;
			tGear.x = -tGear.width*0.5;
			tGear.y = -tGear.height*0.5;
			
			var tTxt:TextField = addChild(new TextField()) as TextField;
			tTxt.defaultTextFormat = new TextFormat("Verdana", 32, 0xC2C2DA);
			tTxt.autoSize = TextFieldAutoSize.CENTER;
			tTxt.text = "Loading...";
			tTxt.x = pX - (tTxt.textWidth * 0.5);
			tTxt.y = pY + tGear.height*0.5 + 10;
			
			tGear = null;
			tTxt = null;
			
			addEventListener(Event.ENTER_FRAME, _update);
		}
		
		public function dispose() : void {
			removeEventListener(Event.ENTER_FRAME, _update);
		}
		
		private function _update(e:Event) : void {
			var dt : Number = 0.012;
			if(_loadingSpinner != null) {
				_loadingSpinner.rotation += 360 * dt;
			}
		}
	}
}