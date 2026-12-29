import os
import subprocess
import tempfile
from pathlib import Path

suite = Path(__file__).resolve().parent
root = suite.parents[1]
settings = root / "Swiftgram" / "SGSettingsUI" / "Sources"
links = (root / "Swiftgram/SGSimpleSettings/Sources/AyuGramLinkSafety.swift").read_text()
assistant = (settings / "AyuGramAssistant.swift").read_text()
server = (root / "Swiftgram/SGSimpleSettings/Sources/AyuGramServer.swift").read_text()
screen = (settings / "AyuGramSettingsScreen.swift").read_text()

# Newgram ships without a relay: a `.invalid` address keeps the server off. The switch itself is
# tested with an address that turns it on, as it works once Newgram has a relay of its own.
SHIPPED = 'address = "https://relay.newgram.invalid"'
assert SHIPPED in server and "return AyuGramServer.isAvailable && " in server, "The shipped build has no server"
server = server.replace(SHIPPED, 'address = "https://relay.newgram.test"')


def section(text, start, end):
    first = text.index(start)
    return text[first:text.index(end, first)]


source = "\n".join([
    (suite / "TestStubs.swift").read_text(),
    server,
    section(links, "public enum AyuGramLinkSafety", "    public static var isVulnerableSystem:"),
    "    public static var isVulnerableSystem = true",
    section(links, "    public static func normalizedHost(", "    public static var noticeShown:"),
    "}",
    section(assistant, "private let ayuGramAssistantKeyService", "private struct AyuGramAssistantMessage"),
    section(assistant, "func ayuGramAssistantClean(", "var ayuGramLastServedModel"),
    section(screen, "private func ayuOpenKeyEditor(", "private func ayuScreenOpenLink("),
    (suite / "Consent.swift").read_text(),
]).replace("UserDefaults.standard", "testDefaults")

with tempfile.TemporaryDirectory(prefix="ayu-consent-") as work:
    swift = Path(work) / "main.swift"
    swift.write_text(source)
    subprocess.run([os.environ.get("SWIFT", "swift"), "-warnings-as-errors", "-module-cache-path",
                    str(Path(work) / "modules"), str(swift)], check=True,
                   env={**os.environ, "HOME": work, "XDG_CONFIG_HOME": work, "TMPDIR": work})
