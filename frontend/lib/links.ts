// Only safe same-site routes and HTTPS external destinations. No raw HTML.
export function safeHref(value?:string):string|undefined {
 if(typeof value!=="string"||/[\u0000-\u0020\\]/.test(value))return;
 if(value.startsWith("/")&&!value.startsWith("//")&&!/%(?:2f|5c|00|0a|0d)/i.test(value))return value;
 try {const u=new URL(value);if(u.protocol==="https:"&&!u.username&&!u.password)return u.href;}catch{}
}
