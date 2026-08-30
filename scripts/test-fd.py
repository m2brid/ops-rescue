import os

fds = []
try:
    for i in range(3000):
        fds.append(os.open("/dev/null", os.O_RDONLY))
        if i % 500 == 0:
            print(f"opened {i} fds")
except OSError as e:
    print(f"FAILED at {len(fds)} fds: {e}")
