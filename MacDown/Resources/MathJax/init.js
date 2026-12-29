window.MathJax = {
  tex: { packages: { '[-]': ['autoload', 'require'] } },
  options: { enableMenu: false },
  startup: {
    pageReady: function () {
      return MathJax.startup.defaultPageReady().then(function () {
        const messages = window.webkit && window.webkit.messageHandlers;
        if (messages && messages.previewLayout) {
          messages.previewLayout.postMessage('math');
        }
      });
    }
  }
};
