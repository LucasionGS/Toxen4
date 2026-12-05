#ifndef RUNNER_PROTOCOL_REGISTRATION_H_
#define RUNNER_PROTOCOL_REGISTRATION_H_

// Registers this executable as the handler of toxen:// links (DL-01) under
// HKEY_CURRENT_USER\Software\Classes\toxen, as Electron's
// setAsDefaultProtocolClient did for Toxen3. The installer registers it too;
// this only writes when the key is missing or names an executable that no
// longer exists, so a moved or portable copy still receives links. Debug
// builds never register, so a development build doesn't take links over.
void RegisterProtocolIfMissing();

#endif  // RUNNER_PROTOCOL_REGISTRATION_H_
