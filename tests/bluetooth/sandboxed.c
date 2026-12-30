// Stands in for the Mac App Store app in CI: it is signed with the app's own
// sandbox (no incoming connections, Bluetooth allowed) and starts the Bluetooth
// program the way the game does, so a wrong signature shows up there and not
// in App Review. tests/bluetooth/mac_sandbox.sh builds and signs both.
#include <libgen.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <sys/wait.h>
#include <unistd.h>

int main(int argc, char **argv) {
	(void)argc;
	// The sandbox is really on: nothing may listen.
	struct sockaddr_in here = {.sin_len = sizeof here, .sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
	int s = socket(AF_INET, SOCK_STREAM, 0);
	if (bind(s, (struct sockaddr *)&here, sizeof here) == 0 && listen(s, 1) == 0) {
		fprintf(stderr, "This app may listen for connections: the sandbox is off\n");
		return 3;
	}
	close(s);
	char path[4096];
	snprintf(path, sizeof path, "%s/xoria-bluetooth", dirname(argv[0]));
	pid_t pid = fork();
	if (pid == 0) {
		execl(path, path, (char *)NULL);
		perror(path);
		_exit(4);
	}
	close(STDIN_FILENO);
	close(STDOUT_FILENO);
	int status = 0;
	waitpid(pid, &status, 0);
	return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
}
