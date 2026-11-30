"""Run trusted local Python exercises in a timed child process."""
import contextlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys


def grade(payload):
    lesson = payload["lesson"]
    feedback = []
    output = io.StringIO()
    try:
        with contextlib.redirect_stdout(output):
            namespace = {"__name__": "__mission__"}
            exec(lesson["prelude"], namespace)
            exec(compile(payload["code"], "mission.py", "exec"), namespace)
            for number, check in enumerate(lesson["checks"], 1):
                try:
                    exec(check, namespace)
                    feedback.append(f"PASS  Case {number}")
                except AssertionError:
                    feedback.append(f"FAIL  Case {number} · {check}")
                except Exception as error:
                    feedback.append(f"FAIL  Case {number} · {type(error).__name__}: {error}")
    except ModuleNotFoundError as error:
        feedback.append(f"{error}. Install the mission libraries for this interpreter using Settings.")
    except BaseException as error:
        feedback.append(f"{type(error).__name__}: {error}")
    passed = sum(line.startswith("PASS") for line in feedback)
    if output.getvalue():
        feedback.append("\nYour output\n" + output.getvalue()[:1200])
    return {"ok": passed == len(lesson["checks"]), "message": "\n".join(feedback)}


def main():
    request, response = map(Path, sys.argv[1:3])
    if len(sys.argv) == 4:
        result = grade(json.loads(request.read_text(encoding="utf-8")))
        response.write_text(json.dumps(result), encoding="utf-8")
        return
    try:
        env = {**os.environ, "OPENBLAS_NUM_THREADS": "1", "OMP_NUM_THREADS": "1"}
        subprocess.run(
            [sys.executable, "-E", __file__, str(request), str(response), "worker"],
            timeout=25, check=True, env=env, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        if response.exists():
            return
        message = "The Python program exited before reporting its results."
    except subprocess.TimeoutExpired:
        message = "Time limit reached. Check for infinite loops and try again."
    except (OSError, subprocess.CalledProcessError):
        message = "Python stopped unexpectedly. Check your code and interpreter settings."
    response.write_text(json.dumps({"ok": False, "message": message}), encoding="utf-8")


if __name__ == "__main__":
    main()
