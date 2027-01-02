// Copyright (c) 2027 Bida Sim fork authors.
//
// store.mjs: what has been paid for at the App Store. The game only says which purchase it means; whether
// there is one, of what, and whether the money has gone back, is asked of Apple itself.
//   POST /me/bought       {"transaction"}: this purchase is for my account → {"pack","coins"}, or 409 {"why"}:
//                         "none": no such purchase, or paid back; "other": it belongs to another account
//   POST /apple/notify    Apple says that something has become of a purchase. Anybody can send that, so it
//                         only makes us ask Apple again
// Needs the secrets APPLE_KEY (the .p8 file of an In-App Purchase key), APPLE_KEY_ID and APPLE_ISSUER.

export const BUNDLE = "vn.thien.bidasim";
export const PRODUCTS = { [`${BUNDLE}.table`]: "table", [`${BUNDLE}.all`]: "all", [`${BUNDLE}.upgrade`]: "upgrade" };      // as in game/scripts/store.gd
const AT = ["https://api.storekit.itunes.apple.com", "https://api.storekit-sandbox.itunes.apple.com"];      // (the second: TestFlight, and Apple's own people who try the game)

const base64 = (bytes) => btoa(String.fromCharCode(...new Uint8Array(bytes))).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
const inside = (text) => JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(text.split(".")[1].replaceAll("-", "+").replaceAll("_", "/")), (c) => c.charCodeAt(0))));
const words = (what) => base64(new TextEncoder().encode(JSON.stringify(what)));

/// What we show Apple: signed with our key, good for five minutes.
export async function pass(env, now = Date.now()) {
  const der = Uint8Array.from(atob(env.APPLE_KEY.replace(/-----[^-]+-----|\s/g, "")), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const at = Math.floor(now / 1000);
  const said = `${words({ alg: "ES256", kid: env.APPLE_KEY_ID, typ: "JWT" })}.${words({ iss: env.APPLE_ISSUER, iat: at, exp: at + 300, aud: "appstoreconnect-v1", bid: BUNDLE })}`;
  return `${said}.${base64(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(said)))}`;
}

export const APPLE = {
  ready: (env) => Boolean(env.APPLE_KEY && env.APPLE_KEY_ID && env.APPLE_ISSUER),

  /// The purchase with this number: {"id","what","good"}, null when there is none of ours. Throws when Apple does not answer.
  async look(env, number) {
    const Authorization = `Bearer ${await pass(env)}`;
    for (const at of AT) {
      const got = await fetch(`${at}/inApps/v1/transactions/${number}`, { headers: { Authorization }, signal: AbortSignal.timeout(8000) });
      if (got.status === 404 || got.status === 400) continue;
      if (got.status !== 200) throw new Error(`apple ${got.status}`);
      const t = inside((await got.json()).signedTransactionInfo);      // (it comes from Apple over TLS: no need to check who signed it)
      if (t.bundleId !== BUNDLE || !Object.hasOwn(PRODUCTS, t.productId) || !/^\d{1,24}$/.test(t.originalTransactionId)) return null;
      return { id: t.originalTransactionId, what: PRODUCTS[t.productId], good: !t.revocationDate && t.inAppOwnershipType !== "FAMILY_SHARED" };
    }
    return null;
  },
};

/// The number of the purchase that a message of Apple's is about, "" for none.
export function about(said) {
  try {
    const id = String(inside(inside(said.signedPayload).data.signedTransactionInfo).transactionId);
    return /^\d{1,24}$/.test(id) ? id : "";
  } catch {
    return "";
  }
}

/// What these purchases, {number: what}, come to. The step up counts only for who has the small pack.
export function comes_to(paid, given = "") {
  const all = Object.values(paid);
  if (given === "all" || all.includes("all") || (all.includes("upgrade") && (given === "table" || all.includes("table")))) return "all";
  return given === "table" || all.includes("table") ? "table" : "";
}
