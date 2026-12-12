package
{
	import flash.desktop.NativeApplication;
	import flash.display.*;
	import flash.events.*;
	import flash.net.*;
	import flash.system.*;
	import flash.utils.*;
	import flash.utils.setTimeout;
	
	import flash.text.TextField;
	import flash.text.TextFormat;
	import flash.text.TextFieldAutoSize;
	import flash.text.TextFormatAlign;
	
	import ext.ParentAppSystem;

	[SWF(backgroundColor="0x6A7495" , width="900" , height="425")]
	public class AppMain extends MovieClip
	{
		// Assets
		[Embed (source="icon.png")]
		public static const loaderIconAsset:Class;
		
		// Constants
		private static const URL      : String = "http://projects.fewfre.com/a801/tools/toolsapp/tools.swf"; // http:// on purpose since certs causing issues on w7
		private static const URL_BASE : String = "http://projects.fewfre.com/a801/tools/toolsapp/"; // http:// on purpose since certs causing issues on w7
		
		// Storage
		private var _loader:Loader;
		private var _loadingDisplay:LoaderDisplay;
		private var _errorMessage:TextField;
		
		// Constructor
		public function AppMain() {
			super();
			stage.align = StageAlign.TOP;
			stage.scaleMode = StageScaleMode.SHOW_ALL;
			
			_loadingDisplay = new LoaderDisplay(stage.stageWidth * 0.5, stage.stageHeight * 0.5, loaderIconAsset);
			addChild(_loadingDisplay);
			
			ParentAppSystem.start();
			
			_startLoad();
		}
		
		// Removes the spinner and any error text, but leaves the loaded SWF
		private function _removeLoadingUI() : void {
			if(_loadingDisplay) {
				_loadingDisplay.dispose();
				if(_loadingDisplay.parent) removeChild(_loadingDisplay);
				_loadingDisplay = null;
			}
			if(_errorMessage) {
				if(_errorMessage.parent) removeChild(_errorMessage);
				_errorMessage = null;
			}
		}
		
		////////////////////////////////////
		// Loading Logic
		////////////////////////////////////
		
		private function _startLoad() : void {
			_attemptLoad();
		}

		private function _attemptLoad(pTries:Number=0) : void {
			// Only the first COMPLETE, error event or thrown error of this attempt counts, so it can't start two retries / loads
			var tHandled:Boolean = false;
			try {
				var url : String = URL;
				if(pTries > 5 && pTries <= 10) {
					url = url.replace("https://", "http://");
				}
				var swfLoader:URLLoader = new URLLoader();
				swfLoader.dataFormat = "binary";//URLLoaderDataFormat.BINARY;
				swfLoader.addEventListener(Event.COMPLETE, function(e:Event):void{
					if(tHandled) return;
					tHandled = true;
					_onLoadComplete(e, pTries);
				});
				if(pTries == 11) {
					// weird possible fix for 2032 error - https://community.adobe.com/t5/air-discussions/android-air-app-random-error-2032-stream-error-httpstatusevent-0/td-p/4016276
					swfLoader.addEventListener(HTTPStatusEvent.HTTP_RESPONSE_STATUS, function(e:HTTPStatusEvent):void{ trace('http status : ' + e.status); });
				}
				// IOErrorEvent and SecurityErrorEvent both extend ErrorEvent, so one handler covers both
				var tOnError:Function = function(e:ErrorEvent):void{
					if(tHandled) return;
					tHandled = true;
					if(pTries == 11) {
						// If the forced load fails too, _onLoadComplete goes back to retrying
						_displayErrorMessage("Attempting forced load");
						_onLoadComplete(e, pTries);
						return;
					}
					var message:String = "(_attemptLoad)["+e.type+":"+e.errorID+"] "+e.text;
					if(pTries > 0) {
						message += "\nRetries: "+pTries;
						if(pTries > 5 && pTries <= 10) {
							message += " -- testing without HTTPS";
						}
						if(pTries == 10) {
							message += " -- next load will test HTTPS again and will attempt force loading it";
						}
						// if(pTries > 25) {
						// 	message += " -- assuming your internet is working, I'm not really sure what is wrong :(";
						// }
					}
					_retryLoad(message, pTries);
				};
				swfLoader.addEventListener(IOErrorEvent.IO_ERROR, tOnError);
				swfLoader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, tOnError);
				var tRequest:URLRequest = new URLRequest(url + "?d=" + _getCacheBreak(pTries));
				if (NativeApplication.nativeApplication) tRequest.data = new URLVariables("cache=no+cache");
				tRequest.requestHeaders.push(new URLRequestHeader("pragma", "no-cache"));
				swfLoader.load(tRequest);
			}
			catch(e) {
				// load() can also throw (e.g. a SecurityError) instead of dispatching an event
				if(tHandled) return;
				tHandled = true;
				_retryLoad("(_attemptLoad)["+e.name+":"+e.errorID+"] "+e.message+"\nRetries: "+pTries, pTries);
			}
		}

		private function _retryLoad(pMessage:String, pTries:Number) : void {
			_displayErrorMessage(pMessage);
			// Never stop retrying, but slow down once the first round of attempts has failed
			setTimeout(_attemptLoad, pTries < 10 ? 1000 : 5000, pTries+1);
		}

		private function _onLoadComplete(event:Event, pTries:Number) : void {
			var logs:Array = [];
			// Only the first failure of this load counts (e.g. loadBytes throwing and then also dispatching IO_ERROR),
			// so it can't start two retries
			var tFailed:Boolean = false;
			var tFail:Function = function(pMessage:String):void{
				if(tFailed) return;
				tFailed = true;
				_onSwfLoadFailed(pMessage, pTries);
			};
			try {
				// Setup loader
				logs.push('[a] (last ditch attempt)');
				var loadedUrlLoader:URLLoader = URLLoader(event.currentTarget);
				logs.push('[b:'+Number(!!loadedUrlLoader)+']');
				logs.push('[c:'+loadedUrlLoader.dataFormat+', '+loadedUrlLoader.bytesLoaded+'/'+loadedUrlLoader.bytesTotal+']');

				// Catches error pages (e.g. a captive portal's HTML) and empty/partial data from a forced load
				var tBytes:ByteArray = loadedUrlLoader.data as ByteArray;
				if(!_isSwf(tBytes)) {
					tFail("(_onLoadComplete) Downloaded file isn't a SWF ("+(tBytes ? tBytes.length : 0)+" bytes)");
					return;
				}

				var ctx:LoaderContext = new LoaderContext();
				ctx.allowCodeImport = true;
				ctx.parameters = { swfUrlBase:URL_BASE };
				
				logs.push('[d]');
				// Add SWF to stage
				_loader = new Loader();
				_loader.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR, function(e:IOErrorEvent):void{
					setTimeout(tFail, 0, "(_onLoadComplete)["+e.type+":"+e.errorID+"] "+e.text);
				});
				// Only hide the loading screen once the SWF has actually loaded, so a failure can still retry
				_loader.contentLoaderInfo.addEventListener(Event.COMPLETE, function(e:Event):void{ _removeLoadingUI(); });
				logs.push('[e]');
				_loader.loadBytes(tBytes, ctx);
				logs.push('[f]');
				// Added right away (not on COMPLETE) so the loaded SWF already has a stage when its constructor runs
				addChild(_loader);
				logs.push('[g]');
			}
			catch(e) {
				tFail("(_onLoadComplete)["+e.name+":"+e.errorID+"] - "+e.message+JSON.stringify(logs));
			}
		}

		private function _onSwfLoadFailed(pMessage:String, pTries:Number) : void {
			if(_loader) {
				if(_loader.parent) removeChild(_loader);
				_loader.unloadAndStop();
				_loader = null;
			}
			_retryLoad(pMessage+"\nRetries: "+pTries, pTries);
		}
		
		////////////////////////////////////
		// Helpers
		////////////////////////////////////
		
		private function _getCacheBreak(pTries:Number=0) : String {
			// Unique on every launch and every retry, so a new tools.swf is picked up right away
			// (same aim as the no-cache header / param in _attemptLoad)
			return new Date().time + "-" + pTries;
		}
		
		// Checks for the "FWS" / "CWS" / "ZWS" signature (uncompressed / zlib / LZMA SWF)
		private function _isSwf(pBytes:ByteArray) : Boolean {
			if(!pBytes || pBytes.length < 8) return false;
			var tSignature:String = String.fromCharCode(pBytes[0], pBytes[1], pBytes[2]);
			return tSignature == "FWS" || tSignature == "CWS" || tSignature == "ZWS";
		}

		private function _displayErrorMessage(message:String) : void {
			if(!_errorMessage) {
				var tFormat:TextFormat = new TextFormat("Verdana", 16, 0xFF0000);
				tFormat.align = TextFormatAlign.CENTER;

				var txt:TextField = _errorMessage = addChild(new TextField()) as TextField;
				txt.defaultTextFormat = tFormat;
				// Fixed width with wrapping, so long messages (like the log dump) wrap instead of running off the stage
				txt.multiline = true;
				txt.wordWrap = true;
				txt.width = stage.stageWidth - 40;
				// With wordWrap on, autoSize only grows the height
				txt.autoSize = TextFieldAutoSize.LEFT;
				txt.x = 20;
				txt.y = 20;
				txt = null;
			}
			_errorMessage.text = message;
		}
	}
}

import flash.display.Sprite;
import flash.display.Bitmap;
import flash.text.TextField;
import flash.text.TextFormat;
import flash.text.TextFieldAutoSize;
import flash.events.Event;

class LoaderDisplay extends Sprite
{
	private var _loadingSpinner : Sprite;
	
	public function LoaderDisplay(pX:Number, pY:Number, loaderIconAsset:Class) {
		super();
		
		// Separate sprite from gear, since we want it to rotate around center
		_loadingSpinner = addChild(new Sprite()) as Sprite;
		_loadingSpinner.x = pX;
		_loadingSpinner.y = pY;
		
		var gear:Bitmap = _loadingSpinner.addChild(new loaderIconAsset()) as Bitmap;
		gear.x = -gear.width*0.5;
		gear.y = -gear.height*0.5;
		
		var txt:TextField = addChild(new TextField()) as TextField;
		txt.defaultTextFormat = new TextFormat("Verdana", 32, 0xC2C2DA);
		txt.autoSize = TextFieldAutoSize.CENTER;
		txt.text = "Loading...";
		txt.x = pX - (txt.textWidth * 0.5);
		txt.y = pY + gear.height*0.5 + 10;
		
		gear = null;
		txt = null;
		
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