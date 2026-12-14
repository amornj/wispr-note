#!/usr/bin/env python3
"""Generate a deterministic, checked-in Xcode project using only Python's standard library."""
import hashlib
import json
from pathlib import Path
import struct
import zlib

ROOT = Path(__file__).resolve().parents[1]

def identifier(value): return hashlib.sha1(value.encode()).hexdigest()[:24].upper()
def quote(value): return json.dumps(str(value), ensure_ascii=False)
def plist(value, depth=0):
    tab = "\t" * depth
    if isinstance(value, dict):
        return "{\n" + "".join("\t"*(depth+1) + quote(k) + " = " + plist(v, depth+1) + ";\n" for k,v in value.items()) + tab + "}"
    if isinstance(value, list): return "(\n" + "".join("\t"*(depth+1) + plist(v, depth+1) + ",\n" for v in value) + tab + ")"
    return quote(value)

def icon():
    root = ROOT / "WisprNote/Resources/Assets.xcassets"
    directory = root / "AppIcon.appiconset"; directory.mkdir(parents=True, exist_ok=True)
    width = 1024
    pixels = bytearray()
    for y in range(width):
        pixels.append(0)
        for x in range(width):
            inside = False
            for center, height in [(308,180),(410,330),(512,470),(614,330),(716,180)]:
                dx = abs(x-center); dy = abs(y-512)
                if dx <= 25 and dy <= height/2-25 or dx*dx + max(0,dy-(height/2-25))**2 <= 25**2:
                    inside = True; break
            pixels.extend((193,166,245) if inside else (16,18,23))
    def chunk(name, data): return struct.pack(">I",len(data)) + name + data + struct.pack(">I",zlib.crc32(name+data)&0xffffffff)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width,width,8,2,0,0,0)) + chunk(b"IDAT",zlib.compress(pixels,9)) + chunk(b"IEND",b"")
    (directory/"AppIcon.png").write_bytes(png)
    (directory/"Contents.json").write_text(json.dumps({"images":[{"filename":"AppIcon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}},indent=2)+"\n")
    (root/"Contents.json").write_text('{"info":{"author":"xcode","version":1}}\n')

def generate():
    objects = {}
    def add(object_key, isa, **values):
        key = identifier(object_key); objects[key] = {"isa": isa, **values}; return key
    files = {}
    for path in sorted([*ROOT.glob("Shared/*.swift"),*ROOT.glob("Core/*.swift"),*ROOT.glob("WisprNote/**/*.swift"),*ROOT.glob("WisprKeyboard/*.swift")]):
        relative = path.relative_to(ROOT).as_posix()
        files[relative] = add("file:"+relative,"PBXFileReference",lastKnownFileType="sourcecode.swift",path=relative,sourceTree="<group>")
    for path, kind in [("Config/Shared.xcconfig","text.xcconfig"),("WisprNote/Resources/Models","folder"),
                       ("WisprNote/Resources/Licenses","folder"),("WisprNote/Resources/PrivacyInfo.xcprivacy","text.xml"),
                       ("WisprNote/Resources/Assets.xcassets","folder.assetcatalog"),
                       ("Libraries/WNSpeech.xcframework","wrapper.xcframework"),("Libraries/WNTranslation.xcframework","wrapper.xcframework")]:
        files[path] = add("file:"+path,"PBXFileReference",lastKnownFileType=kind,path=path,sourceTree="<group>")
    app_product = add("app-product","PBXFileReference",explicitFileType="wrapper.application",path="Wispr Note.app",sourceTree="BUILT_PRODUCTS_DIR")
    keyboard_product = add("keyboard-product","PBXFileReference",explicitFileType="wrapper.app-extension",path="WisprKeyboard.appex",sourceTree="BUILT_PRODUCTS_DIR")
    products = add("products","PBXGroup",children=[app_product,keyboard_product],name="Products",sourceTree="<group>")
    group = add("main-group","PBXGroup",children=list(files.values())+[products],sourceTree="<group>")
    def build(name, file, settings=None):
        return add(name,"PBXBuildFile",fileRef=file,**({"settings":settings} if settings else {}))
    def phase(object_key, isa, members, **kwargs):
        return add(object_key,isa,buildActionMask="2147483647",files=members,runOnlyForDeploymentPostprocessing="0",**kwargs)
    app_sources = phase("app-sources","PBXSourcesBuildPhase",[build("app:"+path,reference) for path,reference in files.items() if path.endswith(".swift") and not path.startswith("WisprKeyboard/")])
    kb_sources = phase("keyboard-sources","PBXSourcesBuildPhase",[build("keyboard:"+path,reference) for path,reference in files.items() if path.endswith(".swift") and (path.startswith("Shared/") or path.startswith("WisprKeyboard/"))])
    resources = phase("app-resources","PBXResourcesBuildPhase",[build("resource:"+path,reference) for path,reference in files.items() if path.startswith("WisprNote/Resources/")])
    frameworks = [files["Libraries/"+name+".xcframework"] for name in ("WNSpeech","WNTranslation")]
    app_frameworks = phase("app-frameworks","PBXFrameworksBuildPhase",[build("link:"+str(index),ref) for index,ref in enumerate(frameworks)])
    kb_frameworks = phase("keyboard-frameworks","PBXFrameworksBuildPhase",[])
    embed_frameworks = phase("embed-frameworks","PBXCopyFilesBuildPhase",[build("embed:"+str(index),ref,{"ATTRIBUTES":["CodeSignOnCopy","RemoveHeadersOnCopy"]}) for index,ref in enumerate(frameworks)],dstPath="",dstSubfolderSpec="10",name="Embed Frameworks")
    embed_keyboard = phase("embed-keyboard","PBXCopyFilesBuildPhase",[build("embed-keyboard-file",keyboard_product,{"ATTRIBUTES":["RemoveHeadersOnCopy"]})],dstPath="",dstSubfolderSpec="13",name="Embed App Extensions")
    validate = phase("verify-models","PBXShellScriptBuildPhase",[],name="Verify bundled offline models",shellPath="/bin/bash",shellScript='set -euo pipefail\ncd "$PROJECT_DIR"\nif [ -x .venv/bin/python ]; then .venv/bin/python scripts/models.py verify; else python3 scripts/models.py verify; fi\n',alwaysOutOfDate="1",inputPaths=[],outputPaths=[])
    def config_list(name, settings):
        configurations = []
        for configuration in ("Debug","Release"):
            values = {**settings, "SWIFT_OPTIMIZATION_LEVEL":"-Onone" if configuration=="Debug" else "-O"}
            if configuration == "Debug": values["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] = "DEBUG"
            configurations.append(add(name+configuration,"XCBuildConfiguration",baseConfigurationReference=files["Config/Shared.xcconfig"],buildSettings=values,name=configuration))
        return add(name+"-configs","XCConfigurationList",buildConfigurations=configurations,defaultConfigurationIsVisible="0",defaultConfigurationName="Release")
    common = {"SDKROOT":"iphoneos","SUPPORTED_PLATFORMS":"iphoneos iphonesimulator","CLANG_CXX_LANGUAGE_STANDARD":"c++17","ENABLE_BITCODE":"NO","DEBUG_INFORMATION_FORMAT":"dwarf-with-dsym","GCC_OPTIMIZATION_LEVEL":"s"}
    project_configs = config_list("project",common)
    app_configs = config_list("app",{
        "PRODUCT_NAME":"Wispr Note","PRODUCT_MODULE_NAME":"WisprNote","PRODUCT_BUNDLE_IDENTIFIER":"$(WN_BUNDLE_PREFIX)",
        "INFOPLIST_FILE":"WisprNote/Info.plist","CODE_SIGN_ENTITLEMENTS":"WisprNote/WisprNote.entitlements",
        "SWIFT_OBJC_BRIDGING_HEADER":"WisprNote/BridgingHeader.h",
        "HEADER_SEARCH_PATHS":["$(inherited)","$(PROJECT_DIR)/Native/Speech","$(PROJECT_DIR)/Native/Translation"],
        "FRAMEWORK_SEARCH_PATHS":["$(inherited)","$(PROJECT_DIR)/Libraries"],
        "LD_RUNPATH_SEARCH_PATHS":["$(inherited)","@executable_path/Frameworks"],
        "ASSETCATALOG_COMPILER_APPICON_NAME":"AppIcon","ENABLE_PREVIEWS":"YES",
    })
    kb_configs = config_list("keyboard",{
        "PRODUCT_NAME":"WisprKeyboard","PRODUCT_MODULE_NAME":"WisprKeyboard","PRODUCT_BUNDLE_IDENTIFIER":"$(WN_BUNDLE_PREFIX).keyboard",
        "INFOPLIST_FILE":"WisprKeyboard/Info.plist","CODE_SIGN_ENTITLEMENTS":"WisprKeyboard/WisprKeyboard.entitlements",
        "APPLICATION_EXTENSION_API_ONLY":"YES","SKIP_INSTALL":"YES",
        "LD_RUNPATH_SEARCH_PATHS":["$(inherited)","@executable_path/Frameworks","@executable_path/../../Frameworks"]
    })
    project_id = identifier("project")
    keyboard_id = add("keyboard-target","PBXNativeTarget",buildConfigurationList=kb_configs,buildPhases=[kb_sources,kb_frameworks],buildRules=[],dependencies=[],name="WisprKeyboard",productName="WisprKeyboard",productReference=keyboard_product,productType="com.apple.product-type.app-extension")
    proxy = add("keyboard-proxy","PBXContainerItemProxy",containerPortal=project_id,proxyType="1",remoteGlobalIDString=keyboard_id,remoteInfo="WisprKeyboard")
    dependency = add("keyboard-dependency","PBXTargetDependency",target=keyboard_id,targetProxy=proxy)
    app_id = add("app-target","PBXNativeTarget",buildConfigurationList=app_configs,buildPhases=[validate,app_sources,app_frameworks,resources,embed_frameworks,embed_keyboard],buildRules=[],dependencies=[dependency],name="WisprNote",productName="Wispr Note",productReference=app_product,productType="com.apple.product-type.application")
    add("project","PBXProject",attributes={"BuildIndependentTargetsInParallel":"YES","LastUpgradeCheck":"1600","TargetAttributes":{app_id:{"CreatedOnToolsVersion":"16.0","SystemCapabilities":{"com.apple.ApplicationGroups.iOS":{"enabled":"1"},"com.apple.BackgroundModes":{"enabled":"1"}}},keyboard_id:{"CreatedOnToolsVersion":"16.0","SystemCapabilities":{"com.apple.ApplicationGroups.iOS":{"enabled":"1"}}}}},buildConfigurationList=project_configs,compatibilityVersion="Xcode 14.0",developmentRegion="en",hasScannedForEncodings="0",knownRegions=["en","Base"],mainGroup=group,productRefGroup=products,projectDirPath="",projectRoot="",targets=[app_id,keyboard_id])
    root = {"archiveVersion":"1","classes":{},"objectVersion":"56","objects":objects,"rootObject":project_id}
    destination = ROOT / "WisprNote.xcodeproj"; destination.mkdir(exist_ok=True)
    (destination/"project.pbxproj").write_text("// !$*UTF8*$!\n"+plist(root)+"\n",encoding="utf-8")
    schemes = destination/"xcshareddata/xcschemes"; schemes.mkdir(parents=True,exist_ok=True)
    reference = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app_id}" BuildableName="Wispr Note.app" BlueprintName="WisprNote" ReferencedContainer="container:WisprNote.xcodeproj"/>'
    (schemes/"WisprNote.xcscheme").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{reference}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"/>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>\n''',encoding="utf-8")

if __name__ == "__main__": icon(); generate(); print("Generated WisprNote.xcodeproj")

