# TODO: Combined Task - Controller Sidebar, Pointer Gyro-Only, Smooth Mode Transitions

**1. Controller Sidebar Option & Perfect Layout**
- [ ] Update sidebar to GridView.count(2) for perfect 2-column look
- [ ] Add ControllerMode.controller enum
- [ ] Add controller mode option in sidebar (sports_esports, 'Controller')
- [ ] Add _modeTitle/_modeDescription for controller
- [ ] Add _buildActiveView case for ControllerView
- [ ] Add _startControllerModePipelines (no-op)

**2. Pointer Mode: Disable Camera (Gyro Only)**
- [ ] Modify _startPointerModePipelines: gyro/sensor only, no camera/torch/stream

**3. Smooth Mode/Orientation Transitions**
- [ ] Add _isTransitioning bool + overlay loader
- [ ] _setMode: debounce, stagger stop pipelines -> setState -> new pipelines -> orientation -> delayed false
- [ ] Extend AnimatedSwitcher to 400ms with layoutBuilder/curves

**Progress:** Ready to implement in lib/screens/home_screen.dart
