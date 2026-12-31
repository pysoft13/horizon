// Compléments pour Chromium 102 (QtWebEngine 6.4), injectés à la création de chaque page
(function () {
    function def(o, n, f) {
        if (o && !o[n]) Object.defineProperty(o, n, { value: f, writable: true, configurable: true });
    }
    function clone(v, seen) {
        if (typeof v === "function" || typeof v === "symbol") throw new DOMException("Non clonable", "DataCloneError");
        if (v === null || typeof v !== "object") return v;
        if (seen.has(v)) return seen.get(v);
        if (v instanceof Date) return new Date(v.getTime());
        if (v instanceof RegExp) return new RegExp(v.source, v.flags);
        if (v instanceof ArrayBuffer) return v.slice(0);
        if (typeof Blob !== "undefined" && v instanceof Blob) return v;
        if (ArrayBuffer.isView(v)) return new v.constructor(v.buffer.slice(0), v.byteOffset, v instanceof DataView ? v.byteLength : v.length);
        var o = v instanceof Map ? new Map() : v instanceof Set ? new Set() : Array.isArray(v) ? new Array(v.length) : {};
        seen.set(v, o);
        if (v instanceof Map) v.forEach(function (x, k) { o.set(clone(k, seen), clone(x, seen)); });
        else if (v instanceof Set) v.forEach(function (x) { o.add(clone(x, seen)); });
        else Object.keys(v).forEach(function (k) { o[k] = clone(v[k], seen); });
        return o;
    }
    def(window, "structuredClone", function (v) { return clone(v, new Map()); });

    function at(i) {
        i = Math.trunc(i) || 0;
        if (i < 0) i += this.length;
        return i < 0 || i >= this.length ? undefined : this[i];
    }
    [Array.prototype, String.prototype, Object.getPrototypeOf(Int8Array.prototype)].forEach(function (p) { def(p, "at", at); });
    def(Object, "hasOwn", function (o, k) { return Object.prototype.hasOwnProperty.call(o, k); });
    def(Array.prototype, "findLastIndex", function (f, t) {
        for (var i = this.length - 1; i >= 0; i--) if (f.call(t, this[i], i, this)) return i;
        return -1;
    });
    def(Array.prototype, "findLast", function (f, t) { var i = this.findLastIndex(f, t); return i < 0 ? undefined : this[i]; });
    def(Array.prototype, "toSorted", function (f) { return Array.from(this).sort(f); });
    def(Array.prototype, "toReversed", function () { return Array.from(this).reverse(); });
    def(Promise, "withResolvers", function () {
        var r = {};
        r.promise = new this(function (a, b) { r.resolve = a; r.reject = b; });
        return r;
    });
    def(Array.prototype, "toSpliced", function () { var c = Array.from(this); c.splice.apply(c, arguments); return c; });
    def(Array.prototype, "with", function (i, v) {
        var c = Array.from(this), n = i < 0 ? i + c.length : i;
        if (n < 0 || n >= c.length) throw new RangeError("Invalid index");
        c[n] = v;
        return c;
    });
    def(Object, "groupBy", function (items, f) {
        var o = Object.create(null), i = 0;
        for (var x of items) { var k = f(x, i++); (o[k] || (o[k] = [])).push(x); }
        return o;
    });
    def(window.URL, "canParse", function (u, b) { try { new URL(u, b); return true; } catch (e) { return false; } });
    def(window.AbortSignal, "timeout", function (ms) {
        var c = new AbortController();
        setTimeout(function () { c.abort(new DOMException("Délai dépassé", "TimeoutError")); }, ms);
        return c.signal;
    });
    def(window.crypto, "randomUUID", function () {
        return "10000000-1000-4000-8000-100000000000".replace(/[018]/g, function (c) {
            return (c ^ crypto.getRandomValues(new Uint8Array(1))[0] & 15 >> c / 4).toString(16);
        });
    });

    // Remonte les erreurs de la page dans les logs
    window.addEventListener("error", function (e) { if (String(e.message).indexOf("ResizeObserver loop") === 0) return; console.error("[page] " + e.message + " " + e.filename + ":" + e.lineno); });
    window.addEventListener("unhandledrejection", function (e) { console.error("[promise] " + ((e.reason && e.reason.stack) || e.reason)); });
})();

// Couleurs oklch() (Chrome 111) : on ajoute une copie des feuilles de style avec des couleurs rgb
if (window.top === window) (function () {
    var done = new WeakSet(), ours = new WeakSet(), slots = [];
    function rgb(all, L, C, H, A) {
        function num(x, full) { return x.slice(-1) === "%" ? parseFloat(x) / 100 * full : parseFloat(x); }
        L = num(L, 1); C = num(C, 0.4); H = parseFloat(H) * Math.PI / 180;
        var a = C * Math.cos(H), b = C * Math.sin(H);
        var l = Math.pow(L + 0.3963377774 * a + 0.2158037573 * b, 3),
            m = Math.pow(L - 0.1055613458 * a - 0.0638541728 * b, 3),
            s = Math.pow(L - 0.0894841775 * a - 1.2914855480 * b, 3);
        var v = [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                 -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                 -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s].map(function (x) {
            x = x <= 0.0031308 ? 12.92 * x : 1.055 * Math.pow(x, 1 / 2.4) - 0.055;
            return Math.round(Math.min(1, Math.max(0, x)) * 255);
        });
        return "rgba(" + v.join(",") + "," + (A ? num(A, 1) : 1) + ")";
    }
    function adapt(css, base) {
        return css
            .replace(/oklch\(\s*([\d.]+%?)\s+([\d.]+%?)\s+([\d.]+)(?:deg)?\s*(?:\/\s*([\d.]+%?)\s*)?\)/g, rgb)
            .replace(/url\(\s*(['"]?)(?!data:|https?:|\/\/|#)([^'")]+)\1\s*\)/g,
                function (m, q, u) { return 'url("' + new URL(u, base).href + '")'; });
    }
    function handle(text, label, base, slot) {
        if (text.indexOf("oklch(") < 0) return;
        try {
            var s = new CSSStyleSheet();
            s.replaceSync(adapt(text, base));
            ours.add(s);
            slots[slot] = s; // ordre du document conservé
            document.adoptedStyleSheets = document.adoptedStyleSheets.filter(function (x) { return !ours.has(x); }).concat(slots.filter(Boolean));
        } catch (e) { console.error("[CSS] " + e.message); }
    }
    setInterval(function () {
        document.querySelectorAll('style, link[rel="stylesheet"]').forEach(function (el) {
            if (done.has(el)) return;
            if (el.tagName === "LINK") {
                done.add(el);
                var slot = slots.push(null) - 1, base = el.href;
                var label = el.href.slice(0, 90);
                fetch(el.href).then(function (r) { return r.text(); }).then(function (t) { handle(t, label, base, slot); })
                    .catch(function () { console.error("[CSS] illisible " + label); });
            } else if (el.textContent) {
                done.add(el);
                handle(el.textContent, "<style>", document.baseURI, slots.push(null) - 1);
            }
        });
    }, 1000);
})();
