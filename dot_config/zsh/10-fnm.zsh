# STOPGAP: move to provisioning (ansible) when ready.
# --use-on-cd switches the node version when entering a directory with a
# .node-version or .nvmrc file.
if command -v fnm >/dev/null 2>&1; then
    eval "$(fnm env --use-on-cd --shell zsh)"
fi
