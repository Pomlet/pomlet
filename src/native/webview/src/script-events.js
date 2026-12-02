// Reports script start/error/rejection/load categories.
(() => {
    const handler = window.webkit.messageHandlers.pomletScript;
    const post = category => handler.postMessage(category);
    addEventListener('error', () => post(1));
    addEventListener('unhandledrejection', () => post(2));
    addEventListener('load', () => post(3));
    post(0);
})();
