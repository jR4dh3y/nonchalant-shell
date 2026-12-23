.pragma library

// Icon metadata comes from desktop entries, windows, tray clients and D-Bus.
function allowed(value) {
    if (!value || value.startsWith("//"))
        return false;
    if (value.startsWith("/") || !value.includes(":"))
        return true;
    return value.startsWith("file:///") || value.startsWith("image://")
        || value.startsWith("qrc:/") || value.startsWith("data:image/");
}

function localOrEmpty(value) {
    return typeof value === "string" && allowed(value) ? value : "";
}
