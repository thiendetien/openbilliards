// Copyright (c) 2027 Bida Sim fork authors.

//! Buying at the App Store (StoreKit). The sheet, the money and the password are Apple's; here it is only
//! asked what the things cost, for one of them, and told what has become of it. A purchase stays open at
//! Apple, and is told again each time the game starts, until `finish`: the relay has put it into the
//! account by then. Used by game/scripts/store.gd.

use std::sync::{Arc, Mutex};

use godot::prelude::*;
use objc2::rc::{Allocated, Retained};
use objc2::runtime::{AnyClass, AnyObject};
use objc2::{class, define_class, msg_send, DefinedClass, MainThreadMarker, MainThreadOnly};
use objc2_foundation::{NSError, NSObject, NSObjectProtocol, NSString};

#[link(name = "StoreKit", kind = "framework")]
extern "C" {}

type Obj = Retained<AnyObject>;
type News = Arc<Mutex<Vec<String>>>;

// SKPaymentTransactionState
const BOUGHT: isize = 1;
const FAILED: isize = 2;
const RESTORED: isize = 3;
const WAITING: isize = 4;          // somebody else has to allow it: a parent
const PUT_AWAY: isize = 2;         // SKErrorPaymentCancelled

fn queue() -> Obj {
    unsafe { msg_send![class!(SKPaymentQueue), defaultQueue] }
}

fn each(list: &AnyObject) -> Vec<Obj> {
    let n: usize = unsafe { msg_send![list, count] };
    (0..n).map(|i| unsafe { msg_send![list, objectAtIndex: i] }).collect()
}

fn text(of: Option<Retained<NSString>>) -> String {
    of.map(|s| s.to_string()).unwrap_or_default()
}

fn state(t: &AnyObject) -> isize {
    unsafe { msg_send![t, transactionState] }
}

/// The number of the purchase: of the first one, when this is only the same again.
fn number(t: &AnyObject) -> String {
    let first: Option<Obj> = unsafe { msg_send![t, originalTransaction] };
    text(match first {
        Some(first) if state(t) == RESTORED => unsafe { msg_send![&*first, transactionIdentifier] },
        _ => unsafe { msg_send![t, transactionIdentifier] },
    })
}

fn done(t: &AnyObject) {
    unsafe { msg_send![&*queue(), finishTransaction: t] }
}

/// What it costs here, as Apple writes it.
fn price(p: &AnyObject) -> String {
    unsafe {
        let f: Obj = msg_send![class!(NSNumberFormatter), new];
        let _: () = msg_send![&*f, setNumberStyle: 2usize];        // (of a currency)
        let here: Obj = msg_send![p, priceLocale];
        let _: () = msg_send![&*f, setLocale: &*here];
        let much: Obj = msg_send![p, price];
        text(msg_send![&*f, stringFromNumber: &*much])
    }
}

struct Said {
    news: News,
    goods: Mutex<Vec<Obj>>,        // SKProduct
}

define_class!(
    // SAFETY: NSObject has no rules for those who extend it, and this has no Drop.
    #[unsafe(super(NSObject))]
    #[thread_kind = MainThreadOnly]
    #[ivars = Said]
    struct Ear;

    unsafe impl NSObjectProtocol for Ear {}

    // (SKPaymentTransactionObserver, SKProductsRequestDelegate)
    impl Ear {
        #[unsafe(method(paymentQueue:updatedTransactions:))]
        fn updated(&self, _queue: &AnyObject, all: &AnyObject) {
            for t in each(all) {
                match state(&t) {
                    BOUGHT | RESTORED => self.say(format!("bought {}", number(&t))),
                    WAITING => self.say("waiting".into()),
                    FAILED => {
                        let why: Option<Retained<NSError>> = unsafe { msg_send![&*t, error] };
                        let code = why.map_or(0, |e| e.code());
                        self.say(if code == PUT_AWAY { "closed".into() } else { format!("failed {code}") });
                        done(&t);
                    }
                    _ => {}
                }
            }
        }

        #[unsafe(method(paymentQueueRestoreCompletedTransactionsFinished:))]
        fn restored(&self, _queue: &AnyObject) {
            self.say("restored".into());
        }

        #[unsafe(method(paymentQueue:restoreCompletedTransactionsFailedWithError:))]
        fn not_restored(&self, _queue: &AnyObject, why: &NSError) {
            self.say(if why.code() == PUT_AWAY { "closed".into() } else { format!("failed {}", why.code()) });
        }

        #[unsafe(method(productsRequest:didReceiveResponse:))]
        fn told(&self, _request: &AnyObject, answer: &AnyObject) {
            let list: Obj = unsafe { msg_send![answer, products] };
            let goods = each(&list);
            for p in &goods {
                self.say(format!("price {} {}", text(unsafe { msg_send![&**p, productIdentifier] }), price(p)));
            }
            *self.ivars().goods.lock().unwrap() = goods;
        }

        #[unsafe(method(request:didFailWithError:))]
        fn not_told(&self, _request: &AnyObject, _why: &NSError) {
            self.say("no-prices".into());
        }
    }
);

impl Ear {
    fn say(&self, what: String) {
        self.ivars().news.lock().unwrap().push(what);
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct AppStore {
    news: News,
    ear: Option<Retained<Ear>>,
    asked: Option<Obj>,            // the last SKProductsRequest, which must live until it is answered
}

#[godot_api]
impl AppStore {
    /// Listens from now on. False: nothing can be bought on this device (a parent may have said so).
    #[func]
    fn start(&mut self) -> bool {
        let Some(main) = MainThreadMarker::new() else { return false };
        let kind: &AnyClass = class!(SKPaymentQueue);
        if self.ear.is_none() {
            let said = Said { news: self.news.clone(), goods: Mutex::default() };
            let ear: Retained<Ear> = unsafe { msg_send![super(Ear::alloc(main).set_ivars(said)), init] };
            let _: () = unsafe { msg_send![&*queue(), addTransactionObserver: &*ear] };
            self.ear = Some(ear);
        }
        unsafe { msg_send![kind, canMakePayments] }
    }

    /// Asks what these cost; comes as "price <id> <price>" for each there is.
    #[func]
    fn ask(&mut self, ids: PackedStringArray) {
        let Some(ear) = &self.ear else { return };
        unsafe {
            let set: Obj = msg_send![class!(NSMutableSet), new];
            for id in ids.as_slice() {
                let _: () = msg_send![&*set, addObject: &*NSString::from_str(&id.to_string())];
            }
            let blank: Allocated<AnyObject> = msg_send![class!(SKProductsRequest), alloc];
            let request: Obj = msg_send![blank, initWithProductIdentifiers: &*set];
            let _: () = msg_send![&*request, setDelegate: &**ear];
            let _: () = msg_send![&*request, start];
            self.asked = Some(request);
        }
    }

    /// Apple's own sheet comes up. False: its price has not been heard.
    #[func]
    fn buy(&self, id: GString) -> bool {
        let Some(ear) = &self.ear else { return false };
        let goods = ear.ivars().goods.lock().unwrap();
        let Some(p) = goods.iter().find(|p| text(unsafe { msg_send![&***p, productIdentifier] }) == id.to_string()) else { return false };
        unsafe {
            let payment: Obj = msg_send![class!(SKPayment), paymentWithProduct: &**p];
            let _: () = msg_send![&*queue(), addPayment: &*payment];
        }
        true
    }

    /// Everything this Apple account has bought comes again, and then "restored".
    #[func]
    fn restore(&self) {
        let _: () = unsafe { msg_send![&*queue(), restoreCompletedTransactions] };
    }

    /// The purchase is in the account (or never will be).
    #[func]
    fn finish(&self, which: GString) {
        let all: Obj = unsafe { msg_send![&*queue(), transactions] };
        for t in each(&all) {
            if matches!(state(&t), BOUGHT | RESTORED) && number(&t) == which.to_string() {
                done(&t);
            }
        }
    }

    /// What has happened since: "price <id> <price>", "no-prices", "bought <number>", "waiting", "closed", "failed <code>", "restored".
    #[func]
    fn news(&self) -> PackedStringArray {
        self.news.lock().unwrap().drain(..).map(|s| GString::from(&s)).collect()
    }
}

impl Drop for AppStore {
    fn drop(&mut self) {
        if let Some(ear) = &self.ear {
            let _: () = unsafe { msg_send![&*queue(), removeTransactionObserver: &**ear] };
            if let Some(r) = &self.asked {
                let _: () = unsafe { msg_send![&**r, setDelegate: None::<&AnyObject>] };
            }
        }
    }
}
