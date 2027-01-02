// Copyright (c) 2026 Bida Sim fork authors.

//! The sheet iOS has for signing in on a web page: it comes up over the game, knows the accounts
//! Safari knows, and goes away by itself when the page sends it to an address of ours. Only that
//! sheet ever sees the address, no other app. Used by game/scripts/login_door.gd.

use std::cell::RefCell;
use std::sync::{Arc, Mutex};

use block2::RcBlock;
use godot::prelude::*;
use objc2::rc::Retained;
use objc2::runtime::ProtocolObject;
use objc2::{define_class, msg_send, AnyThread, DefinedClass, MainThreadMarker, MainThreadOnly};
use objc2_authentication_services::{ASWebAuthenticationPresentationContextProviding, ASWebAuthenticationSession};
use objc2_foundation::{NSError, NSObject, NSObjectProtocol, NSString, NSURL};
use objc2_ui_kit::{UIView, UIWindow};

define_class!(
    // SAFETY: NSObject has no rules for those who extend it, and this has no Drop.
    #[unsafe(super(NSObject))]
    #[thread_kind = MainThreadOnly]
    #[ivars = Retained<UIWindow>]
    struct Over;

    unsafe impl NSObjectProtocol for Over {}

    unsafe impl ASWebAuthenticationPresentationContextProviding for Over {
        #[unsafe(method_id(presentationAnchorForWebAuthenticationSession:))]
        fn anchor(&self, _session: &ASWebAuthenticationSession) -> Retained<UIWindow> {
            self.ivars().clone()
        }
    }
);

type Sheet = (Retained<ASWebAuthenticationSession>, Retained<Over>);

thread_local! {
    /// The last one that has ended. iOS says so while the sheet is still on its way out, so it is
    /// let go of only when the next one has ended.
    static LAST: RefCell<Option<Sheet>> = const { RefCell::new(None) };
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct WebSignIn {
    end: Arc<Mutex<Option<String>>>,
    // (both must live as long as the sheet)
    open: Option<Sheet>,
}

#[godot_api]
impl WebSignIn {
    /// `view`: DisplayServer.window_get_native_handle(WINDOW_VIEW). False: it could not be shown.
    #[func]
    fn start(&mut self, url: GString, scheme: GString, view: i64) -> bool {
        self.close();                     // (an earlier one that is still up)
        self.end = Arc::default();        // (and what it has to say comes too late)
        let Some(main) = MainThreadMarker::new() else { return false };
        // SAFETY: Godot's own view, which outlives this call; we are on the main thread.
        let Some(view) = (unsafe { (view as *const UIView).as_ref() }) else { return false };
        let Some(window) = view.window() else { return false };
        let Some(url) = NSURL::URLWithString(&NSString::from_str(&url.to_string())) else { return false };
        let end = self.end.clone();
        let done = RcBlock::new(move |to: *mut NSURL, why: *mut NSError| {
            // SAFETY: null, or good for as long as this block runs.
            let to = unsafe { to.as_ref() }.and_then(|u| u.absoluteString()).map(|s| s.to_string());
            let code = unsafe { why.as_ref() }.map_or(1, |e| e.code());      // 1: put away by the player
            *end.lock().unwrap() = Some(to.unwrap_or_else(|| if code == 1 { "closed".into() } else { format!("error:{code}") }));
        });
        let over: Retained<Over> = unsafe { msg_send![super(Over::alloc(main).set_ivars(window)), init] };
        #[allow(deprecated)] // (what replaces it needs iOS 17.4)
        unsafe {
            let session = ASWebAuthenticationSession::initWithURL_callbackURLScheme_completionHandler(
                ASWebAuthenticationSession::alloc(), &url, Some(&NSString::from_str(&scheme.to_string())), RcBlock::as_ptr(&done));
            session.setPresentationContextProvider(Some(ProtocolObject::from_ref(&*over)));
            let shown = session.start();
            self.open = Some((session, over));
            shown
        }
    }

    /// "" while the sheet is up, then once the address it was sent to, or "closed", or "error:<code>".
    #[func]
    fn ended(&mut self) -> GString {
        let Some(how) = self.end.lock().unwrap().take() else { return GString::new() };
        LAST.with(|last| last.replace(self.open.take()));
        GString::from(&how)
    }

    #[func]
    fn close(&mut self) {
        if let Some(sheet) = self.open.take() {
            unsafe { sheet.0.cancel() };
            LAST.with(|last| last.replace(Some(sheet)));
        }
    }
}
