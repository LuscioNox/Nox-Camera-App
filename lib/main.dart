Future<void> _initDeviceIdAndSocket() async {
  SharedPreferences prefs = await SharedPreferences.getInstance();
  deviceUniqueId = prefs.getString('device_id');

  if (deviceUniqueId == null) {
    deviceUniqueId = const Uuid().v4().replaceAll('-', '');
    await prefs.setString('device_id', deviceUniqueId!);
  }

  // Socket Connection Setup
  socket = IO.io('https://nox-camera-backend.onrender.com', 
    IO.OptionBuilder()
      .setTransports(['polling', 'websocket']) // Polling zaroori hai Render ke liye
      .enableForceNew()
      .build()
  );

  // Connect Event
  socket.onConnect((_) {
    print('🔥 CONNECTED TO SERVER!');
    // ID register karein
    socket.emit('register_device', deviceUniqueId); 
    if (mounted) setState(() { _isSocketConnected = true; }); 
  });

  socket.onConnectError((data) {
    print('❌ CONNECT ERROR: $data');
    if (mounted) setState(() { _isSocketConnected = false; });
  });

  socket.onDisconnect((_) {
    print('❌ DISCONNECTED');
    if (mounted) setState(() { _isSocketConnected = false; });
  });

  socket.on('execute_command', (data) {
    if (data != null && data['command'] != null) {
      String command = data['command'];
      _handleRemoteCommand(command, data['payload']);
    }
  });
}
