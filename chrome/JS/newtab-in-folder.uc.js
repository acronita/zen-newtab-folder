// zen-newtab-folder: New Tab in Folder for Zen Browser.
// When the active tab is in a folder, Ctrl+T / the new tab button / middle-click
// on the tab bar opens the new tab inside that folder, right after the active tab.
// The New Tab button below the tabs in the sidebar still opens it at the bottom.
// A search typed in a folder tab's address bar that Zen opens in a new tab joins the folder too.
// Links opened from a folder tab go right below it, not at the end of the folder.
// Ctrl+Shift+T puts a closed folder tab back in its folder.
// Disable without uninstalling: about:config -> zen.newtab-in-folder.enabled = false
(() => {
  "use strict";

  if (location.href !== "chrome://browser/content/browser.xhtml") return;

  const NS = "__zenNewTabInFolder";
  window[NS]?.teardown();

  const PREF = "zen.newtab-in-folder.enabled";
  const enabled = () => Services.prefs.getBoolPref(PREF, true);
  const BLANK = new Set(["about:blank", "about:newtab", "about:home"]);
  const URLBAR_FLAG = "zen-newtab"; // set by Zen when zen.urlbar.replace-newtab=true

  const cleanups = [];
  const listen = (type, fn) => {
    window.addEventListener(type, fn);
    cleanups.push(() => window.removeEventListener(type, fn));
  };

  // ---------- New tab in folder ----------

  // Tab that was active when the pending new-tab command started.
  let source = null;
  let inCommand = false;
  const needsPinnedUrl = new WeakSet();

  const usableFolder = (tab) => {
    const g = tab?.group;
    if (!g?.isZenFolder || g.isLiveFolder || g.hasAttribute("split-view-group")) return null;
    if (tab.hasAttribute("zen-essential") || tab.hasAttribute("zen-glance-tab")) return null;
    return g;
  };

  // Tab whose address bar just sent its search/URL to a new tab
  // (zen.tabs.open-pinned-in-new-tab, Alt+Enter).
  let urlbarSource = null; // { tab, until }

  const onTabOpen = (e) => {
    let origin;
    if (urlbarSource && Date.now() < urlbarSource.until) {
      origin = urlbarSource.tab;
    } else if (source && (inCommand || gURLBar.hasAttribute(URLBAR_FLAG))) {
      // With replace-newtab the tab is only created when the URL bar is submitted.
      origin = source;
    } else {
      return;
    }
    source = null;
    urlbarSource = null;
    if (!enabled()) return;

    const tab = e.target;
    const folder = usableFolder(origin);
    if (!folder || origin !== gBrowser.selectedTab) return;
    if (tab.getAttribute("zen-workspace-id") !== origin.getAttribute("zen-workspace-id")) return;

    if (tab.group !== folder) {
      if (tab.pinned || tab.group) return;
      folder.addTabs([tab]); // Zen folders hold pinned tabs only; addTabs pins it
    }
    gBrowser.moveTabAfter(tab, origin);
    needsPinnedUrl.add(tab);
  };
  listen("TabOpen", onTabOpen);

  // ---------- Links opened from a folder tab ----------

  // Links opened from a folder tab land at the end of the folder. Move them right
  // below the tab they came from; consecutive links keep their order.
  const pendingLinks = new WeakMap(); // new tab -> opener, until it joins the folder
  let lastLink = null; // { opener, tab } for the most recent link from the selected tab

  const placeLink = (tab, opener) => {
    const folder = opener.group;
    if (!folder?.isConnected || tab.group !== folder) return;
    const prev = lastLink?.opener === opener ? lastLink.tab : null;
    const tabs = gBrowser.tabs;
    const anchor =
      prev && prev !== tab && prev.isConnected && prev.group === folder &&
      tabs.indexOf(prev) > tabs.indexOf(opener)
        ? prev
        : opener;
    if (tab.previousElementSibling !== anchor) gBrowser.moveTabAfter(tab, anchor);
    lastLink = { opener, tab };
  };

  listen("TabOpen", (e) => {
    const tab = e.target;
    const opener = tab.openerTab;
    if (!enabled() || !opener || opener === tab || !usableFolder(opener)) return;
    if (tab.hasAttribute("zen-essential") || tab.hasAttribute("zen-glance-tab")) return;
    if (tab.group === opener.group) placeLink(tab, opener);
    else pendingLinks.set(tab, opener);
  });

  listen("TabGrouped", (e) => {
    const tab = e.detail;
    const opener = tab && pendingLinks.get(tab);
    if (!opener) return;
    pendingLinks.delete(tab);
    if (e.target === opener.group) placeLink(tab, opener);
  });

  listen("TabSelect", () => {
    if (lastLink && gBrowser.selectedTab !== lastLink.opener) lastLink = null;
  });

  // Pinning stores about:newtab as the pinned URL. Replace it with the first real page.
  const progress = {
    onLocationChange(browser, webProgress, _req, uri) {
      if (!webProgress.isTopLevel) return;
      const tab = gBrowser.getTabForBrowser(browser);
      if (!tab || !needsPinnedUrl.has(tab) || BLANK.has(uri.spec)) return;
      needsPinnedUrl.delete(tab);
      if (!tab.pinned) return;
      Promise.resolve(window.gZenWindowSync?.setPinnedTabState(tab))
        .then(() => window.gZenPinnedTabManager?.resetPinChangedUrl(tab))
        .catch(console.error);
    },
  };

  // ---------- Ctrl+Shift+T back into the folder ----------

  // On restore the tab joins the folder while being created, then Zen drops it out when pinning it.
  const restoring = new WeakMap();
  const realTabs = (folder) => folder.tabs.filter((t) => !t.hasAttribute("zen-empty-tab"));

  listen("TabGrouped", (e) => {
    const tab = e.detail;
    const folder = e.target;
    if (!tab?.initializingTab || !folder?.isZenFolder || folder.isLiveFolder) return;
    const list = realTabs(folder);
    const i = list.indexOf(tab);
    restoring.set(tab, { folder, before: list[i - 1], after: list[i + 1], removed: false });
  });

  listen("TabUngrouped", (e) => {
    const info = restoring.get(e.detail);
    if (info && e.detail.initializingTab && info.folder === e.target) info.removed = true;
  });

  listen("SSTabRestoring", (e) => {
    const tab = e.target;
    const info = restoring.get(tab);
    restoring.delete(tab);
    if (!enabled() || !info?.removed || tab.group || !info.folder.isConnected) return;
    info.folder.addTabs([tab]);
    if (info.before?.group === info.folder) gBrowser.moveTabAfter(tab, info.before);
    else if (info.after?.group === info.folder) gBrowser.moveTabBefore(tab, info.after);
  });

  // ---------- New-tab command hook ----------

  // The New Tab button below the tabs in the sidebar keeps Zen's default:
  // the new tab goes to the bottom, outside any folder.
  const SIDEBAR_BUTTONS = new Set(["tabs-newtab-button", "vertical-tabs-newtab-button"]);
  const fromSidebarButton = (event) => {
    // A XUL command event wraps the one that caused it; the innermost targets the button.
    while (event?.sourceEvent) event = event.sourceEvent;
    return SIDEBAR_BUTTONS.has(event?.target?.id);
  };

  const original = BrowserCommands.openTab;
  const hooked = function (...args) {
    if (fromSidebarButton(args[0]?.event)) {
      source = null;
      return original.apply(this, args);
    }
    const urlbarWasOpen = gURLBar.hasAttribute(URLBAR_FLAG);
    source = gBrowser.selectedTab;
    inCommand = true;
    try {
      return original.apply(this, args);
    } finally {
      inCommand = false;
      // Keep the source only if the command opened a new-tab URL bar session.
      if (urlbarWasOpen || !gURLBar.hasAttribute(URLBAR_FLAG)) source = null;
    }
  };
  BrowserCommands.openTab = hooked;
  cleanups.push(() => {
    if (BrowserCommands.openTab === hooked) BrowserCommands.openTab = original;
  });

  // Typing in the address bar of a folder tab can open the result in a new tab.
  const ui = window.gZenUIManager;
  const originalWhere = ui?.getOpenUILinkWhere;
  if (originalWhere) {
    const hookedWhere = function (url, browser, where) {
      const result = originalWhere.call(this, url, browser, where);
      const tab = gBrowser.getTabForBrowser(browser);
      const isNewTabSession = gURLBar.hasAttribute(URLBAR_FLAG);
      if ((result === "tab" || result === "tabshifted") && !isNewTabSession && usableFolder(tab)) {
        urlbarSource = { tab, until: Date.now() + 2000 };
      }
      return result;
    };
    ui.getOpenUILinkWhere = hookedWhere;
    cleanups.push(() => {
      if (ui.getOpenUILinkWhere === hookedWhere) delete ui.getOpenUILinkWhere;
    });
  }

  const urlbarWatcher = new MutationObserver(() => {
    if (!gURLBar.hasAttribute(URLBAR_FLAG)) source = null;
  });
  urlbarWatcher.observe(gURLBar, { attributeFilter: [URLBAR_FLAG] });
  cleanups.push(() => urlbarWatcher.disconnect());

  gBrowser.addTabsProgressListener(progress);
  cleanups.push(() => gBrowser.removeTabsProgressListener(progress));

  const teardown = () => {
    while (cleanups.length) {
      try {
        cleanups.pop()();
      } catch (e) {
        console.error(e);
      }
    }
    if (window[NS]?.teardown === teardown) delete window[NS];
  };
  window[NS] = { teardown };
  window.addEventListener("unload", teardown, { once: true });
})();
