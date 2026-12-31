# ProPresenter Nursery Messages

This application provides a simple and effective way to display nursery messages in ProPresenter. It connects to the ProPresenter API to fetch and trigger messages, making it easy for volunteers and staff to manage nursery alerts without needing to access the main ProPresenter interface.

## Screenshots

The running app with sample messages from a mock ProPresenter API. The interface follows the system light/dark setting; the version remains visible in the footer.

<img width="720" alt="Desktop interface with a collapsed address, an on-screen counter, and a grouped message sheet" src="https://github.com/user-attachments/assets/ed400aee-4f50-48f4-8022-b6081ac478f7">

| Phone, light                                                                                                                             | Phone, dark                                                                                                                             |
| ---------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| <img width="260" alt="Phone layout in light mode" src="https://github.com/user-attachments/assets/71725c24-901d-4540-b206-f8ed0331b57b"> | <img width="260" alt="Phone layout in dark mode" src="https://github.com/user-attachments/assets/839b5f2c-5c60-4db6-b3bc-f954260f4456"> |

## Features

- **Connect to ProPresenter Remotely**: Enter the network address of your ProPresenter instance to connect to it.
- **View Available Messages**: The application will list all available messages from your ProPresenter setup.
- **Fill in Message Tokens**: If a message contains tokens (e.g., for a child's name or number), you can easily fill them in before displaying the message.
- **Real-time Updates**: Messages update through ProPresenter's chunked stream. Lost connections reconnect automatically with backoff; the connection status warns when displayed messages may be stale.
- **Localized Interface**: The user interface is available in multiple languages including English, German, Spanish, French, Portuguese, Korean, Norwegian, Czech, Simplified Chinese, Russian, Hindi, Arabic, and Bengali. The application automatically detects your browser's language.
- **Responsive Design**: A single message sheet adapts to phones and tablets, follows the system light/dark setting, and supports right-to-left layouts. Connection status stays visible while scrolling. The version footer and action notifications have their own space, so they never cover message controls.

## How to Use

This section is for end-users who will be operating the application.

1.  **Open the application** in your web browser.
2.  **Enter the network address** for your ProPresenter instance in the input field (e.g., `192.168.1.20:1025`). `http://` is assumed when you leave it out; type `https://` if your server needs it.
3.  The application connects automatically after you stop typing for half a second, or immediately when you press Enter. The connection status stays visible below the address. Clear the address to disconnect immediately. While ProPresenter is unreachable the app keeps retrying; **"Retry"** tries again right away. When you open a bookmarked connection, the address is collapsed under **"ProPresenter connection"** so it is not changed by accident.
4.  For any message, **fill in text token values** in the provided input fields. **"Clear fields"** empties them for the next child. Timer and clock tokens retain their configuration from ProPresenter.
5.  Click the **"Show"** button to trigger the message in ProPresenter.
6.  Click **"Hide"** to clear an active message. You can bookmark or share the connected page's URL to restore the connection later. Older connection links remain supported.

An **"On screen"** label reflects ProPresenter's reported message state. The connection status counts these messages; select the count to jump to the first one. **Message preview** shows your current draft, which may differ from the text last sent to the screen. Editing an address leaves the previous connection running until a valid replacement is ready; the status explains which connection is still active.

The browser must be able to reach ProPresenter's network API. `localhost` refers to the device running the browser, not a different presentation computer. For another computer, use its LAN address and configured API port.

HTTP and HTTPS server addresses are supported, including a reverse-proxy path prefix. Do not include credentials, query parameters, or a fragment. The connection address is encoded in the page URL for bookmarking, not encrypted.

The web host and ProPresenter API can be different origins. ProPresenter or a local reverse proxy must allow the web page's origin through CORS. An HTTPS page connecting to an HTTP LAN endpoint may be blocked by browser mixed-content or local-network access policies. Use a compatible local hosting arrangement or an HTTPS reverse proxy when needed; do not disable browser security protections. Only expose the API to trusted operators on a trusted network.

## How to Run and Deploy for Developers

This section is for developers who want to run the application locally or deploy it to a web server.

### Running in a Development Environment

Use [Node.js](https://nodejs.org/) 24.15 or later in the Node 24 release line, or Node 26+, with npm. CI uses the version in `.node-version`.

1.  **Clone the repository** to your local machine.
2.  **Install the dependencies** by running the following command in the project's root directory:
    ```bash
    npm ci
    ```
3.  **Start the development server** with the following command:
    ```bash
    npm run dev
    ```
4.  Open your web browser and navigate to the local address provided by Vite (usually `http://localhost:5173`).

### Development checks and architecture

Run `npm run format:check`, `npm run lint`, `npm test`, and `npm run build` before submitting changes. Pull requests and releases run these checks automatically. Use `npm run format` to apply Prettier formatting, or `npm run typecheck` to check types without bundling.

The browser connects directly to ProPresenter; no application backend or global state store is required. The API module validates responses and yields messages from an abortable async stream. `useMessages` owns connection lifetime, reconnection, and server state. Message editors own text drafts and keep them across stream updates; switching connections resets them. Connection attempts and show/hide requests have a 15-second timeout; an open stream has none. Show/hide requests are cancelled when their connection is removed, but not when the stream reconnects.

Malformed payloads stop the connection and produce a visible error instead of silently preserving stale data. Each JSON message or message list is limited to 1,048,576 UTF-16 code units in the decoded JSON source, before JSON parsing. Transient transport failures retry with jitter up to a 30-second delay, or immediately when the network or the browser tab returns. Click Retry after correcting a terminal server or protocol error. Address edits update the bookmarkable URL without creating browser-history entries.

Token validation checks names and editable text. Timer, clock, and other ProPresenter-owned configuration passes through unchanged, including fields not described by the [published API schema](https://openapi.propresenter.com/). This avoids rejecting new token layouts or dropping metadata.

Tests use mocked streams and requests, including fragmented UTF-8/JSON, cancellation, retries, message actions, and connection navigation. A live ProPresenter instance is still needed to verify server compatibility and browser network permissions.

TypeScript stays on the latest 6.0 patch while `typescript-eslint` requires TypeScript below 6.1. Upgrade when the compiler and analyzers can use the same version.

Commit `package.json` and `package-lock.json` together after dependency updates. CI uses `npm ci`, which rejects a lockfile that does not match the manifest.

### Deploying to a Static Web Server

To deploy this application, you first need to build the static assets.

1.  **Build the application** by running the following command in the project's root directory:

    ```bash
    npm run build
    ```

    This command will create a `dist` directory containing the optimized static files for your application (HTML, CSS, and JavaScript).

2.  **Host the `dist` directory** with any static web server. A simple option is the `static-web-server` tool.
    - You can find instructions on how to set up `static-web-server` in their official documentation: [Static Web Server - Getting Started](https://static-web-server.net/getting-started/)

Once you have your web server set up, configure it to serve the files from the `dist` directory.

### Automatic updates on Windows

Keep Static Web Server running with its existing local HTTP address. The updater checks [GitHub Releases](https://github.com/sensslen/Cgf.ProPresenter.NurseryMessages/releases) over HTTPS. Volunteers keep their bookmarks and refresh the page after an update.

1. Save [Update-NurseryMessages.ps1](windows/Update-NurseryMessages.ps1) from the repository or the release downloads outside the served folder. The examples use `C:\Nursery\Update-NurseryMessages.ps1` and an existing site at `C:\Nursery\dist`. Substitute your actual paths.
2. Review the script, then run these commands in Windows PowerShell as a user who can write to the site and its parent folder.

   ```powershell
   Unblock-File -LiteralPath "C:\Nursery\Update-NurseryMessages.ps1"
   powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "C:\Nursery\Update-NurseryMessages.ps1" -SiteRoot "C:\Nursery\dist" -Initialize
   ```

   Initialization installs the latest stable release if the site does not already match it, whatever version is there now, including a pre-release. It records the version in `C:\Nursery\dist.updater`. Scheduled runs then install only newer stable versions. If initialization fails, for example without internet access, run it again.

   **Set up with an earlier updater?** It assumed that the site was already current, so an old version may still be installed. Replace the script with the current one and run the `-Initialize` command again.

3. In **Task Scheduler**, choose **Create Task**. Name it `Nursery Messages Update`. Use the same account and select **Run whether user is logged on or not**. Leave **Run with highest privileges** unchecked.
4. Under **Triggers**, add **At startup**, repeat every **1 hour** for **Indefinitely**. Under **Actions**, start `powershell.exe` with these arguments, omitting `-Initialize`.

   ```text
   -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "C:\Nursery\Update-NurseryMessages.ps1" -SiteRoot "C:\Nursery\dist"
   ```

5. Save the task and run it once. Check that **Last Run Result** is `0x0`. The startup trigger takes effect on the next boot.

The updater verifies the ZIP's SHA-256 digest, adds new assets and replaces `index.html` last. It adds `config.json` if the site has none, and otherwise leaves it and older assets in place. If GitHub is unreachable, the site keeps working and the next scheduled run retries. The scheduled task updates the page only. Replace the PowerShell script manually if you need a newer updater.

To roll back, disable the task and copy `dist.updater\previous.html` over `dist\index.html`. Re-enable the task when a newer release is available.

### Presetting the ProPresenter address

To make the app connect to a fixed ProPresenter instance when it opens, edit `config.json` next to `index.html` on the web server. The same file is in each release archive and in `public/config.json` in the repository. It ships with an empty `defaultUrl`, which sets no default address. Set `defaultUrl` to an address; no rebuild is needed:

```json
{
  "defaultUrl": "http://192.168.1.20:1025"
}
```

When the page URL names no address, the app redirects to the page URL for `defaultUrl`, as if an operator had entered it. An address already in the page URL, such as a bookmarked link, is never replaced, and other parts of the page URL are kept. Operators can still change or clear the address in the app. After changing `defaultUrl`, open the app without a `url` parameter to pick up the new address; reloading a page whose URL already holds the old address keeps it. A missing or empty `defaultUrl`, a missing, invalid or unreachable `config.json` (the app waits up to 5 seconds for it), or an invalid address starts the app without a connection; problems are logged to the browser console.

## Releases

This project uses automated releases via GitHub Actions. When a new version tag is pushed to the repository, the build pipeline automatically:

1. Builds the application
2. Creates a release archive containing all static files
3. Creates a GitHub Release with the version number
4. Uploads the build artifacts to the release

### Creating a New Release

To create a new release, maintainers should:

1. Update the version number in `package.json` if needed
2. Create and push a version tag:
   ```bash
   git tag v1.0.0
   git push origin v1.0.0
   ```
3. The GitHub Actions workflow will automatically build and create the release

### Downloading Releases

Users can download pre-built releases from the [Releases page](https://github.com/sensslen/Cgf.ProPresenter.NurseryMessages/releases). Each release includes a ZIP file with all necessary files to deploy the application.

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
