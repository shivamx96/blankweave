#!/usr/bin/env python3
"""blankweave activity: post work in progress to the desktop shell.

The shell owns every activity. This helper only translates a command line
into one JSON request on the shell's `activity` IPC method and reports the
reply; it keeps no state and writes no file.
"""
import argparse
import json
import os
import subprocess
import sys

SHELL = os.environ.get("BLANKWEAVE_QUICKSHELL") or os.path.expanduser("~/.local/share/blankweave/quickshell")
UNREACHABLE = "could not reach the desktop shell; is the Blankweave desktop running and up to date?"
RUN_USAGE = "usage: blankweave activity run [--title <text>] -- <command> [<argument>...]"


def call(request):
    """Send one request. None means the shell could not be reached at all."""
    try:
        done = subprocess.run(
            ["qs", "ipc", "-n", "-p", SHELL, "call", "blankweave", "activity", json.dumps(request)],
            capture_output=True, text=True, timeout=5, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return None
    if done.returncode != 0:
        return None
    try:
        reply = json.loads(done.stdout)
    except ValueError:
        return None
    return reply if isinstance(reply, dict) else None


def fail(message):
    print("blankweave: " + message, file=sys.stderr)
    return 1


def report(reply):
    if reply is None:
        return fail(UNREACHABLE)
    if reply.get("ok") is not True:
        return fail(str(reply.get("error") or "the shell refused the request"))
    return 0


def percent(value):
    try:
        number = int(value)
    except ValueError:
        number = -1
    if not 0 <= number <= 100:
        raise argparse.ArgumentTypeError("progress is a whole number from 0 to 100")
    return number


def positive(value):
    try:
        number = int(value)
    except ValueError:
        number = 0
    if number <= 0:
        raise argparse.ArgumentTypeError("expected a whole number above zero")
    return number


def start(args):
    request = {"action": "start", "title": args.title}
    for key in ("id", "detail", "progress", "pid", "timeout"):
        if getattr(args, key) is not None:
            request[key] = getattr(args, key)
    reply = call(request)
    status = report(reply)
    if status == 0:
        print(reply["id"])
    return status


def update(args):
    request = {"action": "update", "id": args.id}
    for key in ("title", "detail", "progress"):
        if getattr(args, key) is not None:
            request[key] = getattr(args, key)
    if len(request) == 2:
        return fail("nothing to update; pass --title, --detail, or --progress")
    return report(call(request))


def finish(args):
    request = {"action": "finish", "id": args.id, "failed": args.failed}
    if args.detail is not None:
        request["detail"] = args.detail
    return report(call(request))


def listing(_args):
    reply = call({"action": "list"})
    status = report(reply)
    if status == 0:
        print(json.dumps(reply.get("activities", [])))
    return status


def run(args):
    """Run a command as an activity. The command always runs, shell or not."""
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        fail(RUN_USAGE)
        return 2
    title = args.title or " ".join(command)
    # This process owns the activity: if it is killed, the shell ends it.
    reply = call({"action": "start", "title": title, "pid": os.getpid()})
    activity = reply.get("id") if reply and reply.get("ok") is True else None
    try:
        child = subprocess.Popen(command)
    except OSError as error:
        if activity:
            call({"action": "finish", "id": activity, "title": title, "failed": True, "detail": "Could not start"})
        fail(command[0] + ": " + (error.strerror or "could not start"))
        return 127
    while True:
        try:
            status = child.wait()
            break
        except KeyboardInterrupt:
            # The terminal interrupts the command too; wait for it to leave.
            continue
    code = status if status >= 0 else 128 - status
    if activity:
        request = {"action": "finish", "id": activity, "title": title, "failed": code != 0}
        if code != 0:
            request["detail"] = "Exit status " + str(code)
        call(request)
    return code


def main():
    parser = argparse.ArgumentParser(prog="blankweave activity", add_help=False)
    commands = parser.add_subparsers(dest="command_name", required=True)

    entry = commands.add_parser("start", add_help=False)
    entry.add_argument("title")
    entry.add_argument("--id")
    entry.add_argument("--detail")
    entry.add_argument("--progress", type=percent)
    entry.add_argument("--pid", type=positive)
    entry.add_argument("--timeout", type=positive)
    entry.set_defaults(handler=start)

    entry = commands.add_parser("update", add_help=False)
    entry.add_argument("id")
    entry.add_argument("--title")
    entry.add_argument("--detail")
    entry.add_argument("--progress", type=percent)
    entry.set_defaults(handler=update)

    entry = commands.add_parser("finish", add_help=False)
    entry.add_argument("id")
    entry.add_argument("--failed", action="store_true")
    entry.add_argument("--detail")
    entry.set_defaults(handler=finish)

    entry = commands.add_parser("list", add_help=False)
    entry.set_defaults(handler=listing)

    entry = commands.add_parser("run", add_help=False)
    entry.add_argument("--title")
    entry.add_argument("command", nargs=argparse.REMAINDER)
    entry.set_defaults(handler=run)

    args = parser.parse_args()
    return args.handler(args)


if __name__ == "__main__":
    sys.exit(main())
