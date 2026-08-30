import socket
import psutil
import requests

hostname = socket.gethostname()
payload = {
    "hostname": hostname,
    "ip": "192.168.88.12",
    "cpu": psutil.cpu_percent(),
    "mem": psutil.virtual_memory().percent,
    "disk": psutil.disk_usage("/").percent,
    "load": psutil.getloadavg()[0],
}
r = requests.post("http://192.168.88.11/api/v1/report", json=payload, timeout=5)
print("status", r.status_code, "resp", r.text)
