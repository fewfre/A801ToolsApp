package
{
	import ext.ParentAppSystem;

	import flash.display.*;
	import flash.events.*;
	import flash.net.*;
	import flash.system.*;
	import flash.text.TextField;
	import flash.text.TextFieldAutoSize;
	import flash.text.TextFormat;
	import flash.text.TextFormatAlign;
	import flash.utils.*;

	import toolsapp.LoaderDisplay;
	import toolsapp.SwfCache;

	[SWF(backgroundColor="0x6A7495" , width="900" , height="425")]
	public class AppMain extends MovieClip
	{
		// Assets
		[Embed (source="icon.png")]
		public static const loaderIconAsset:Class;
		
		// Constants
		private static const URL      : String = "http://projects.fewfre.com/a801/tools/toolsapp/tools.swf"; // http:// on purpose since certs causing issues on w7
		private static const URL_BASE : String = "http://projects.fewfre.com/a801/tools/toolsapp/"; // http:// on purpose since certs causing issues on w7
		// Copy of tools.swf saved after each successful load, used when it can't be downloaded (relative to File.applicationStorageDirectory)
		private static const CACHE_FILE_PATH : String = "cache/tools.swf";
		// The saved copy is used automatically on the first failure after this long
		private static const CACHE_AUTO_FALLBACK_MS : int = 30000;
		// The "Use saved copy" button shows after this long even if nothing has failed yet (e.g. the server is hanging),
		// unless the download is arriving - then it's checked again after the same delay
		private static const SAVED_COPY_BUTTON_DELAY_MS : int = 5000;
		// A download that receives nothing for this long fails (and gets retried) instead of hanging
		private static const REQUEST_IDLE_TIMEOUT_MS : Number = 20000;

		// Storage
		private var _loader:Loader;
		private var _loadingDisplay:LoaderDisplay;
		private var _errorMessage:TextField;
		private var _savedCopyButton:Sprite;

		// Load state
		private var _urlLoader:URLLoader; // download in progress, so switching to the saved copy can cancel it
		private var _retryTimeout:uint; // pending retry, so switching to the saved copy can cancel it
		private var _savedCopyButtonTimeout:uint;
		private var _loadStartTime:int; // getTimer() when loading started
		private var _lastLoadError:String; // shown over the saved copy, so it doesn't hide why the server failed
		private var _tries:Number = 0;
		private var _swfCache:SwfCache = new SwfCache(CACHE_FILE_PATH);
		private var _loadingFromCache:Boolean = false;
		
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
		
		// Removes the spinner, any error text and the saved copy button, but leaves the loaded SWF
		private function _removeLoadingUI() : void {
			clearTimeout(_savedCopyButtonTimeout);
			_hideSavedCopyButton();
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
			_loadStartTime = getTimer();
			// Failures show the button right away; this covers a server that hangs instead of failing
			_savedCopyButtonTimeout = setTimeout(_offerSavedCopy, SAVED_COPY_BUTTON_DELAY_MS);
			_attemptLoad();
		}

		private function _attemptLoad(pTries:Number=0) : void {
			_tries = pTries;
			// An attempt is only handled while it's still _urlLoader, and handling it clears _urlLoader - so only the first
			// COMPLETE, error event or thrown error counts (it can't start two retries / loads), and events from an attempt
			// that was cancelled (switched to the saved copy) are ignored
			var tSwfLoader:URLLoader;
			try {
				tSwfLoader = _urlLoader = new URLLoader();
				tSwfLoader.dataFormat = "binary";//URLLoaderDataFormat.BINARY;
				tSwfLoader.addEventListener(Event.COMPLETE, function(e:Event):void{
					if(tSwfLoader != _urlLoader) return;
					_urlLoader = null;
					_loadSwfBytes(tSwfLoader.data as ByteArray, true);
				});
				// The server's HTTP status, shown with the error (stays -1 if no response arrived, e.g. no connection).
				// Listening for this was also reported to stop random #2032 errors on Android (AIR 3.x era) -
				// https://community.adobe.com/t5/air-discussions/android-air-app-random-error-2032-stream-error-httpstatusevent-0/td-p/4016276
				var tHttpStatus:int = -1;
				// A text response (e.g. a captive portal's login page, or an error page) can't be the SWF
				var tHasTextResponse:Boolean = false;
				tSwfLoader.addEventListener(HTTPStatusEvent.HTTP_RESPONSE_STATUS, function(e:HTTPStatusEvent):void{
					tHttpStatus = e.status;
					tHasTextResponse = false;
					for each(var tHeader:URLRequestHeader in e.responseHeaders) {
						if(tHeader.name.toLowerCase() == "content-type" && tHeader.value.toLowerCase().indexOf("text/") == 0) tHasTextResponse = true;
					}
				});
				// A download that's arriving beats an old copy, so the saved copy button isn't offered while one is
				// (if it then fails, _retryLoad shows the button again). Error responses (4xx/5xx) and text pages are skipped,
				// since their body arrives as progress too and the button would flicker on every attempt.
				tSwfLoader.addEventListener(ProgressEvent.PROGRESS, function(e:ProgressEvent):void{
					if(tSwfLoader == _urlLoader && tSwfLoader.bytesLoaded > 0 && tHttpStatus < 400 && !tHasTextResponse) _hideSavedCopyButton();
				});
				// IOErrorEvent and SecurityErrorEvent both extend ErrorEvent, so one handler covers both
				var tOnError:Function = function(e:ErrorEvent):void{
					if(tSwfLoader != _urlLoader) return;
					_urlLoader = null;
					var tMessage:String = "(_attemptLoad)["+e.type+":"+e.errorID+"] "+e.text;
					if(tHttpStatus != -1) tMessage += "\nHTTP status: "+tHttpStatus;
					_retryLoad(tMessage);
				};
				tSwfLoader.addEventListener(IOErrorEvent.IO_ERROR, tOnError);
				tSwfLoader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, tOnError);
				var tRequest:URLRequest = new URLRequest(URL + "?d=" + _getCacheBreak(pTries));
				// Every URL is unique (see _getCacheBreak), so a copy in the OS's HTTP cache would never be reused - don't store one
				tRequest.useCache = false;
				tRequest.cacheResponse = false;
				// Without this a server that never answers keeps the attempt open (no failure, so no retry or fallback) for the OS timeout
				tRequest.idleTimeout = REQUEST_IDLE_TIMEOUT_MS;
				tSwfLoader.load(tRequest);
			}
			catch(err) {
				// load() can also throw (e.g. a SecurityError) instead of dispatching an event
				if(tSwfLoader != _urlLoader) return;
				_urlLoader = null;
				_retryLoad("(_attemptLoad)["+err.name+":"+err.errorID+"] "+err.message);
			}
		}

		private function _retryLoad(pMessage:String) : void {
			if(_tries > 0) pMessage += "\nRetries: "+_tries;
			_lastLoadError = pMessage;
			_displayErrorMessage(pMessage);
			if(_swfCache.available) {
				// Give the server a fair chance first, then fall back to the saved copy on its own
				if(getTimer() - _loadStartTime >= CACHE_AUTO_FALLBACK_MS) {
					_loadCachedSwf();
					return;
				}
				// ...or let the user skip the wait
				_showSavedCopyButton();
			}
			// Never stop retrying, but slow down once the first round of attempts has failed
			_retryTimeout = setTimeout(_attemptLoad, _tries < 10 ? 1000 : 5000, _tries+1);
		}

		// Loads the tools SWF (downloaded or the saved copy) and adds it to the stage
		// pSaveOnSuccess: save these bytes as the saved copy once the SWF has loaded
		private function _loadSwfBytes(pBytes:ByteArray, pSaveOnSuccess:Boolean) : void {
			// Only the first failure of this load counts (e.g. loadBytes throwing and then also dispatching IO_ERROR),
			// so it can't start two retries
			var tFailed:Boolean = false;
			var tFail:Function = function(pMessage:String):void{
				if(tFailed) return;
				tFailed = true;
				_onSwfLoadFailed(pMessage);
			};
			var tLoader:Loader;
			var tOnIoError:Function = function(e:IOErrorEvent):void{
				setTimeout(tFail, 0, "(_loadSwfBytes)["+e.type+":"+e.errorID+"] "+e.text);
			};
			// Only hide the loading screen once the SWF has actually loaded, so a failure can still retry
			var tOnComplete:Function = function(e:Event):void{
				tLoader.contentLoaderInfo.removeEventListener(IOErrorEvent.IO_ERROR, tOnIoError);
				tLoader.contentLoaderInfo.removeEventListener(Event.COMPLETE, tOnComplete);
				_removeLoadingUI();
				if(_loadingFromCache) _showSavedCopyNotice();
				if(pSaveOnSuccess) _swfCache.save(pBytes);
			};
			// A SWF is now loading, so there's nothing to switch to - _retryLoad shows the button again if this fails
			_hideSavedCopyButton();
			try {
				// Catches error pages (e.g. a captive portal's HTML) and empty downloads
				if(!_isSwf(pBytes)) {
					tFail("(_loadSwfBytes) File isn't a SWF ("+(pBytes ? pBytes.length : 0)+" bytes)");
					return;
				}

				var ctx:LoaderContext = new LoaderContext();
				ctx.allowCodeImport = true;
				// swfFromCache: lets the loaded SWF know it may be out of date / the server may be unreachable
				ctx.parameters = { swfUrlBase:URL_BASE, swfFromCache:String(_loadingFromCache) };

				// Add SWF to stage
				tLoader = _loader = new Loader();
				tLoader.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR, tOnIoError);
				tLoader.contentLoaderInfo.addEventListener(Event.COMPLETE, tOnComplete);
				_loader.loadBytes(pBytes, ctx);
				// Added right away (not on COMPLETE) so the loaded SWF already has a stage when its constructor runs
				addChild(_loader);
			}
			catch(err) {
				tFail("(_loadSwfBytes)["+err.name+":"+err.errorID+"] - "+err.message);
			}
		}

		private function _onSwfLoadFailed(pMessage:String) : void {
			if(_loader) {
				if(_loader.parent) removeChild(_loader);
				_loader.unloadAndStop();
				_loader = null;
			}
			var tMessage:String = pMessage;
			if(_loadingFromCache) {
				// The saved copy is broken - stop using it and go back to the server
				_loadingFromCache = false;
				_swfCache.markUnusable();
				tMessage = "(saved copy) " + tMessage;
			}
			_retryLoad(tMessage);
		}

		////////////////////////////////////
		// Saved Copy (offline fallback)
		////////////////////////////////////

		private function _loadCachedSwf() : void {
			_cancelNetworkLoad();
			_hideSavedCopyButton();

			var tBytes:ByteArray = _swfCache.read();
			if(!tBytes) {
				_swfCache.markUnusable();
				_retryLoad("(_loadCachedSwf) Couldn't read the saved copy - trying the server again");
				return;
			}
			_loadingFromCache = true;
			_displayErrorMessage("Using the copy saved last time instead of the server");
			_loadSwfBytes(tBytes, false);
		}

		// Shown over the saved copy once it's loaded, so users know it may be out of date, and reports still have the server's error
		private function _showSavedCopyNotice() : void {
			var tNotice:TextField = addChild(new TextField()) as TextField;
			tNotice.defaultTextFormat = new TextFormat("Verdana", 11, 0xFFFFFF);
			tNotice.background = true;
			tNotice.backgroundColor = 0x4A5275;
			tNotice.border = true;
			tNotice.borderColor = 0xC2C2DA;
			tNotice.multiline = true;
			tNotice.wordWrap = true;
			tNotice.selectable = false;
			tNotice.width = stage.stageWidth;
			// With wordWrap on, autoSize only grows the height
			tNotice.autoSize = TextFieldAutoSize.LEFT;
			tNotice.text = "Using the copy saved last time instead of the server (click to hide)"+(_lastLoadError ? "\nLast server error: "+_lastLoadError : "");
			tNotice.y = stage.stageHeight - tNotice.height;
			tNotice.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void{
				if(tNotice.parent) removeChild(tNotice);
			});
		}

		// Called a few seconds after loading starts, for when the server hangs instead of failing
		private function _offerSavedCopy() : void {
			// Not while a SWF is loading (there's nothing to switch to then) - a failure shows the button anyway
			if(_loader || !_swfCache.available) return;
			// A download that's arriving beats an old copy, so don't offer to cancel it - check again later instead
			// (one that stops part way fails on its idle timeout, and failures show the button)
			if(_urlLoader && _urlLoader.bytesLoaded > 0) {
				_savedCopyButtonTimeout = setTimeout(_offerSavedCopy, SAVED_COPY_BUTTON_DELAY_MS);
				return;
			}
			_showSavedCopyButton();
		}

		// Stops the pending retry and any download in progress, so they can't load a second copy
		private function _cancelNetworkLoad() : void {
			clearTimeout(_retryTimeout);
			if(_urlLoader) {
				try { _urlLoader.close(); } catch(err) {} // close() throws if nothing is downloading
				_urlLoader = null;
			}
		}

		// Lets the user skip the retries and use the saved copy straight away
		private function _showSavedCopyButton() : void {
			if(_savedCopyButton) return;
			var tButton:Sprite = _savedCopyButton = addChild(new Sprite()) as Sprite;

			var tText:TextField = tButton.addChild(new TextField()) as TextField;
			tText.defaultTextFormat = new TextFormat("Verdana", 16, 0xFFFFFF);
			tText.autoSize = TextFieldAutoSize.LEFT;
			tText.selectable = false;
			tText.text = "Use saved copy";
			tText.x = 14;
			tText.y = 8;

			tButton.graphics.lineStyle(1, 0xC2C2DA);
			tButton.graphics.beginFill(0x4A5275);
			tButton.graphics.drawRoundRect(0, 0, tText.width + 28, tText.height + 16, 12);
			tButton.graphics.endFill();
			tButton.buttonMode = true;
			tButton.mouseChildren = false;
			tButton.x = (stage.stageWidth - tButton.width) * 0.5;
			tButton.y = stage.stageHeight - tButton.height - 20;
			tButton.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void{ _loadCachedSwf(); });
		}

		private function _hideSavedCopyButton() : void {
			if(!_savedCopyButton) return;
			if(_savedCopyButton.parent) removeChild(_savedCopyButton);
			_savedCopyButton = null;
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

		private function _displayErrorMessage(pMessage:String) : void {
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
			}
			_errorMessage.text = pMessage;
		}
	}
}