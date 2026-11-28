// Numeric page-structure probe for diagnostics. Reads no values.
(() => {
    const visible = element => element.getClientRects().length > 0 &&
        getComputedStyle(element).visibility !== 'hidden';
    const first = selector => [...document.querySelectorAll(selector)].find(visible);
    const body = document.body;
    const style = body && getComputedStyle(body);
    const email = first('input[type=email]');
    const flags = [
        !!body,
        !!body && body.childElementCount > 0,
        !!style && style.display !== 'none',
        !!style && style.visibility !== 'hidden',
        !!email,
        !!first('input[type=password]'),
        document.forms.length > 0,
        innerWidth > 0 && innerHeight > 0,
        document.visibilityState === 'visible',
        document.hasFocus(),
    ].reduce((bits, set, index) => bits | (set ? 1 << index : 0), 0);
    if (!email) return [flags];
    const box = email.getBoundingClientRect();
    return [flags, Math.round(box.left + box.width / 2), Math.round(box.top + box.height / 2)];
})()
