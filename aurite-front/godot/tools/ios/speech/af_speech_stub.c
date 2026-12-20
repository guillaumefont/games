// Desktop stand-in for af_speech_ios.m, only to test the binding locally (never shipped).
#include <stdio.h>
#include <string.h>
static char buf[4096];
const char *af_speech_cmd(const char *op, const char *arg) {
	if (!strcmp(op, "available")) return "1";
	if (!strcmp(op, "state")) return "done";
	snprintf(buf, sizeof buf, "%s|%s", op, arg);
	return buf;
}
