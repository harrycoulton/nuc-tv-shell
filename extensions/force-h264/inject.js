(function() {
  'use strict';
  
  const isUnsupportedCodec = (type) => {
    if (!type || typeof type !== 'string') return false;
    const lower = type.toLowerCase();
    return lower.includes('vp9') || 
           lower.includes('vp09') || 
           lower.includes('av01') || 
           lower.includes('av1') || 
           lower.includes('webm');
  };

  if (window.MediaSource && typeof window.MediaSource.isTypeSupported === 'function') {
    const origIsTypeSupported = window.MediaSource.isTypeSupported;
    window.MediaSource.isTypeSupported = function(type) {
      if (isUnsupportedCodec(type)) {
        return false;
      }
      return origIsTypeSupported.call(this, type);
    };
  }

  if (HTMLMediaElement && HTMLMediaElement.prototype && typeof HTMLMediaElement.prototype.canPlayType === 'function') {
    const origCanPlayType = HTMLMediaElement.prototype.canPlayType;
    HTMLMediaElement.prototype.canPlayType = function(type) {
      if (isUnsupportedCodec(type)) {
        return "";
      }
      return origCanPlayType.call(this, type);
    };
  }

  if (navigator && navigator.mediaCapabilities && typeof navigator.mediaCapabilities.decodingInfo === 'function') {
    const origDecodingInfo = navigator.mediaCapabilities.decodingInfo.bind(navigator.mediaCapabilities);
    navigator.mediaCapabilities.decodingInfo = function(configuration) {
      if (configuration && configuration.video && isUnsupportedCodec(configuration.video.contentType)) {
        return Promise.resolve({
          supported: false,
          smooth: false,
          powerEfficient: false
        });
      }
      return origDecodingInfo(configuration);
    };
  }
})();
