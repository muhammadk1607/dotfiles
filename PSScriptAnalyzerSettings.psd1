# PSScriptAnalyzer settings for the Windows scripts (see .github/workflows/lint.yml).
@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        # Coloured progress output is the point; nothing pipes these scripts.
        'PSAvoidUsingWriteHost'
        # Install scripts change state by design and run unattended; -WhatIf
        # plumbing on every helper would be noise.
        'PSUseShouldProcessForStateChangingFunctions'
        # zoxide's documented PowerShell hook is an Invoke-Expression.
        'PSAvoidUsingInvokeExpression'
        # Plural nouns read better for helpers like Get-RunArguments.
        'PSUseSingularNouns'
        # Set-RegistryValue <path> <name> <value> reads like the registry it edits.
        'PSAvoidUsingPositionalParameters'
    )
}
