"""Validate Xcode references/configuration without Xcode; this is not a Swift build."""
import json
import plistlib
import re
import struct
import xml.etree.ElementTree as ET
from pathlib import Path


class OpenStepParser:
    def __init__(self, source):
        pattern = r'\s+|//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"|[{}()=;,]|[^\s{}()=;,"]+'
        self.tokens = []
        position = 0
        regex = re.compile(pattern, re.S)
        while position < len(source):
            match = regex.match(source, position)
            if not match:
                raise ValueError(f"Unrecognized project syntax at {position}")
            token = match.group()
            position = match.end()
            if token.isspace() or token.startswith(("//", "/*")):
                continue
            self.tokens.append(token)
        self.index = 0

    def take(self, expected=None):
        if self.index >= len(self.tokens):
            raise ValueError("Unexpected end of project file")
        token = self.tokens[self.index]
        self.index += 1
        if expected is not None and token != expected:
            raise ValueError(f"Expected {expected}, got {token}")
        return token

    def value(self):
        token = self.take()
        if token == "{":
            result = {}
            while self.tokens[self.index] != "}":
                key = self.take()
                key = json.loads(key) if key.startswith('"') else key
                if key in result:
                    raise ValueError(f"Duplicate project key: {key}")
                self.take("=")
                result[key] = self.value()
                self.take(";")
            self.take("}")
            return result
        if token == "(":
            result = []
            while self.tokens[self.index] != ")":
                result.append(self.value())
                if self.tokens[self.index] != ")":
                    self.take(",")
            self.take(")")
            return result
        return json.loads(token) if token.startswith('"') else token


def check():
    root = Path(__file__).resolve().parents[1]
    parser = OpenStepParser((root / "Taskloom.xcodeproj/project.pbxproj").read_text(encoding="utf-8"))
    project = parser.value()
    assert parser.index == len(parser.tokens), "Trailing project tokens"
    objects = project["objects"]

    def references(value):
        if isinstance(value, dict):
            for item in value.values():
                references(item)
        elif isinstance(value, list):
            for item in value:
                references(item)
        elif re.fullmatch(r"[A-F0-9]{24}", value):
            assert value in objects, f"Missing object reference: {value}"

    references(project)
    app_project = objects[project["rootObject"]]
    paths = {}

    def visit(object_id, base):
        item = objects[object_id]
        path = base / item.get("path", "")
        if item["isa"] == "PBXGroup":
            for child in item["children"]:
                visit(child, path)
        elif item["isa"] == "PBXFileReference" and item["sourceTree"] == "<group>":
            assert path.exists(), f"Missing source/resource: {path}"
            paths[object_id] = path.resolve()

    visit(app_project["mainGroup"], root)
    target = objects[app_project["targets"][0]]
    sources = []
    for phase_id in target["buildPhases"]:
        phase = objects[phase_id]
        if phase["isa"] == "PBXSourcesBuildPhase":
            sources.extend(paths[objects[item]["fileRef"]] for item in phase["files"])
    expected = set((root / "Taskloom").glob("*.swift")) | set((root / "Sources/TaskloomCore").glob("*.swift"))
    assert len(sources) == len(set(sources)), "Source compiled twice"
    assert set(sources) == {path.resolve() for path in expected}, "App sources do not match target membership"
    for config_id in objects[target["buildConfigurationList"]]["buildConfigurations"]:
        settings = objects[config_id]["buildSettings"]
        assert (root / settings["INFOPLIST_FILE"]).is_file()
        assert settings["TARGETED_DEVICE_FAMILY"] == "1"
    info = plistlib.loads((root / "Taskloom/Info.plist").read_bytes())
    assert info["UIApplicationSceneManifest"]["UIApplicationSupportsMultipleScenes"] is False
    scheme = ET.parse(root / "Taskloom.xcodeproj/xcshareddata/xcschemes/Taskloom.xcscheme")
    for reference in scheme.findall(".//BuildableReference"):
        assert objects[reference.attrib["BlueprintIdentifier"]]["isa"] == "PBXNativeTarget"
    for catalog in (root / "Taskloom/Assets.xcassets").rglob("Contents.json"):
        for image in json.loads(catalog.read_text(encoding="utf-8")).get("images", []):
            filename = image.get("filename")
            if filename:
                image_path = catalog.parent / filename
                assert image_path.is_file(), f"Missing image: {image_path}"
                data = image_path.read_bytes()
                assert data[:8] == b"\x89PNG\r\n\x1a\n"
                width, height, bits, color = struct.unpack(">IIBB", data[16:26])
                assert (width, height, bits, color) == (1024, 1024, 8, 2), "App icon must be opaque 1024px RGB"
    print(f"PASS: parsed project, {len(objects)} object references, {len(sources)} source files, scheme, Info.plist, app icon")
    print("Swift compilation, XCTest and simulator behavior remain unverified here.")


if __name__ == "__main__":
    check()
