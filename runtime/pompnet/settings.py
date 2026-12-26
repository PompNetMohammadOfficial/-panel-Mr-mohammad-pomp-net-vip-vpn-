"""Panel + subscription settings that make everything work on Railway out of the box."""
from common import *


def wanted(base, dom):
    sub_uri = ("https://%s/sub/" % dom) if dom else ""
    return {
        "webListen": "127.0.0.1", "webPort": str(PANEL_PORT), "webBasePath": base,
        "webDomain": "", "webCertFile": "", "webKeyFile": "",
        "subEnable": "true", "subListen": "127.0.0.1", "subPort": str(SUB_PORT), "subPath": "/sub/",
        "subDomain": "", "subCertFile": "", "subKeyFile": "", "subURI": sub_uri,
        "subJsonEnable": "false",
        "timeLocation": "Europe/Berlin",
    }


SOFT = {  # only set when empty, so the admin can still change them
    "subTitle": INBOUND_REMARK, "subUpdates": "12", "subEncrypt": "true", "subShowInfo": "true",
    "subSupportUrl": SUPPORT_URL, "subProfileUrl": SUPPORT_URL, "subAnnounce": ANNOUNCE,
    "remarkModel": "-i", "tgBotEnable": "false",
}


def ensure(c, base, dom):
    changed = []
    for k, v in wanted(base, dom).items():
        # Existing administrator choices (especially subscription routes) are retained.
        if not get_setting(c, k):
            set_setting(c, k, v); changed.append(k)
    for k, v in SOFT.items():
        if not get_setting(c, k):
            set_setting(c, k, v)
    # one-time upgrade of values that were our own earlier defaults (admin choices stay untouched)
    if get_setting(c, "subTitle") in OLD_REMARKS:
        set_setting(c, "subTitle", INBOUND_REMARK)
    legacy_support = {"https://t.me/Super_Jinx", "https://t.me/SuperJinx"}
    for key in ("subSupportUrl", "subProfileUrl"):
        if get_setting(c, key) in legacy_support:
            set_setting(c, key, SUPPORT_URL)
            changed.append(key)
    legacy_announce = "ارائه شده توسط جینکس • با حمایت آقای ایکس فورجی"
    if get_setting(c, "subAnnounce") == legacy_announce:
        set_setting(c, "subAnnounce", ANNOUNCE)
        changed.append("subAnnounce")
    if get_setting(c, "remarkModel") == "-ieo":
        set_setting(c, "remarkModel", "-i")      # config name = exactly the inbound name
        changed.append("remarkModel")
    if changed:
        log("settings enforced:", ", ".join(changed))
    return changed
