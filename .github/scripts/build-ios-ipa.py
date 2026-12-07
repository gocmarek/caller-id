"""Export an Ad Hoc iOS archive on a GitHub-hosted macOS runner."""

import base64
import datetime
import os
from pathlib import Path
import plistlib
import secrets
import shlex
import shutil
import subprocess
import tempfile
from typing import NamedTuple
from uuid import UUID


CERTIFICATE = "IOS_DISTRIBUTION_P12_BASE64"
PASSWORD = "IOS_DISTRIBUTION_P12_PASSWORD"
PROFILES = {
    "IOS_RUNNER_PROFILE_BASE64": "pl.marek.callerid",
    "IOS_CALL_DIRECTORY_PROFILE_BASE64": "pl.marek.callerid.CallDirectory",
}
APP_GROUP = "group.pl.marek.callerid"


class Profile(NamedTuple):
    path: Path
    team: str
    devices: set[str]
    uuid: str


def run(*arguments, capture=False, required=True):
    # Avoid exposing passwords through a CalledProcessError traceback.
    result = subprocess.run(arguments, stdout=subprocess.PIPE if capture else None)
    if required and result.returncode:
        raise SystemExit(f"{arguments[0]} {arguments[1]} failed ({result.returncode}).")
    return result.stdout


def read_profile(encoded, bundle_id, directory):
    profile_path = directory / f"{bundle_id}.mobileprovision"
    profile_path.write_bytes(base64.b64decode(encoded))
    profile = plistlib.loads(run("security", "cms", "-D", "-i", profile_path, capture=True))
    entitlements = profile["Entitlements"]
    team = profile["TeamIdentifier"][0]
    if entitlements.get("application-identifier") != f"{team}.{bundle_id}":
        raise SystemExit(f"Provisioning profile does not match {bundle_id}.")
    if APP_GROUP not in entitlements.get("com.apple.security.application-groups", []):
        raise SystemExit(f"The profile for {bundle_id} must include {APP_GROUP}.")
    devices = set(profile.get("ProvisionedDevices", []))
    if not devices or entitlements.get("get-task-allow"):
        raise SystemExit(f"An Ad Hoc distribution profile is required for {bundle_id}.")
    expires = profile["ExpirationDate"].replace(tzinfo=datetime.timezone.utc)
    if expires <= datetime.datetime.now(datetime.timezone.utc):
        raise SystemExit(f"The provisioning profile for {bundle_id} has expired.")

    uuid = str(UUID(profile["UUID"])).upper()
    return Profile(profile_path, team, devices, uuid)


def build_ipa(signing, directory, output):
    certificate = directory / "distribution.p12"
    certificate.write_bytes(base64.b64decode(signing[CERTIFICATE]))

    runner, extension = [
        read_profile(signing[key], bundle_id, directory)
        for key, bundle_id in PROFILES.items()
    ]
    if runner.team != extension.team or not runner.devices.intersection(extension.devices):
        raise SystemExit("Both profiles must use the same team and share at least one test device.")

    profile_directory = Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles"
    profile_directory.mkdir(parents=True, exist_ok=True)
    for profile in (runner, extension):
        shutil.copyfile(profile.path, profile_directory / f"{profile.uuid}.mobileprovision")

    archive = directory / "CallerID.xcarchive"
    options = directory / "ExportOptions.plist"
    options.write_bytes(plistlib.dumps({
        "method": "release-testing",
        "signingStyle": "manual",
        "signingCertificate": "Apple Distribution",
        "teamID": runner.team,
        "provisioningProfiles": dict(zip(PROFILES.values(), (runner.uuid, extension.uuid))),
        "manageAppVersionAndBuildNumber": False,
    }))

    keychain = directory / "signing.keychain-db"
    keychain_password = secrets.token_urlsafe(24)
    existing_keychains = shlex.split(run("security", "list-keychains", "-d", "user", capture=True).decode())
    run("security", "create-keychain", "-p", keychain_password, keychain)
    try:
        run("security", "unlock-keychain", "-p", keychain_password, keychain)
        run("security", "list-keychains", "-d", "user", "-s", keychain, *existing_keychains)
        run("security", "import", certificate, "-f", "pkcs12", "-k", keychain,
            "-P", signing[PASSWORD], "-T", "/usr/bin/codesign")
        run("security", "set-key-partition-list", "-S", "apple-tool:,apple:,codesign:",
            "-s", "-k", keychain_password, keychain)

        run("flutter", "build", "ios", "--release", "--config-only", "--no-codesign", "--no-pub")
        run("xcodebuild", "-workspace", "ios/Runner.xcworkspace", "-scheme", "Runner",
            "-configuration", "Release", "-destination", "generic/platform=iOS", "-archivePath", archive,
            "CODE_SIGN_STYLE=Manual", "CODE_SIGN_IDENTITY=Apple Distribution",
            f"DEVELOPMENT_TEAM={runner.team}", f"CALLER_ID_RUNNER_PROFILE={runner.uuid}",
            f"CALLER_ID_EXTENSION_PROFILE={extension.uuid}", "archive")
        export = directory / "export"
        run("xcodebuild", "-exportArchive", "-archivePath", archive, "-exportPath", export,
            "-exportOptionsPlist", options)

        ipa_files = list(export.glob("*.ipa"))
        if len(ipa_files) != 1:
            raise SystemExit("Xcode did not export exactly one IPA.")
        extracted = directory / "ipa"
        run("ditto", "-x", "-k", ipa_files[0], extracted)
        apps = list((extracted / "Payload").glob("*.app"))
        if len(apps) != 1:
            raise SystemExit("The IPA does not contain exactly one app.")
        extension = apps[0] / "PlugIns/CallDirectory.appex"
        for bundle in (apps[0], extension):
            if not (bundle / "embedded.mobileprovision").is_file():
                raise SystemExit(f"The IPA is missing the provisioning profile for {bundle.name}.")
            run("codesign", "--verify", "--strict", "--deep", bundle)
        shutil.copyfile(ipa_files[0], output)
    finally:
        if existing_keychains:
            run("security", "list-keychains", "-d", "user", "-s", *existing_keychains, required=False)
        run("security", "delete-keychain", keychain, required=False)


def main():
    signing = {key: os.environ.pop(key, "") for key in (CERTIFICATE, PASSWORD, *PROFILES)}
    if not any(signing.values()):
        print("::notice::Add the four iOS signing secrets to produce an installable IPA.")
        return
    missing = [key for key, value in signing.items() if not value]
    if missing:
        raise SystemExit(f"Missing iOS signing secrets: {', '.join(missing)}.")

    runner_temp = Path(os.environ["RUNNER_TEMP"])
    with tempfile.TemporaryDirectory(dir=runner_temp) as temp:
        build_ipa(signing, Path(temp), runner_temp / "caller-id.ipa")
    with Path(os.environ["GITHUB_OUTPUT"]).open("a") as output:
        output.write("signed=true\n")


if __name__ == "__main__":
    main()
