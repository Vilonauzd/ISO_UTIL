<#
.SYNOPSIS
PowerEXE - Modern PowerShell to EXE Compiler
.EXAMPLE
.\PowerEXE.ps1
.NOTES
Author: Qvert.net
Requires: Windows PowerShell 5.1
Framework: WPF with Modern UI Design
Version: 3.4 (Stable Release - Fixed ShowDialog + STA Runs)
#>
# ==============================================================================
# CHECK POWERSHELL VERSION
# ==============================================================================
if ($PSVersionTable.PSEdition -ne 'Desktop' -or $PSVersionTable.PSVersion.Major -lt 5) {
    $ps51 = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    if (Test-Path $ps51) {
        & $ps51 -NoProfile -ExecutionPolicy Bypass -File $MyInvocation.MyCommand.Path
        exit
    }
    Write-Host "Requires Windows PowerShell 5.1" -ForegroundColor Red
    exit 1
}
# ==============================================================================
# LOAD ASSEMBLIES
# ==============================================================================
try {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Security, System.Windows.Forms, System.Runtime
} catch {
    Write-Host "Cannot load WPF assemblies. Run from Windows PowerShell 5.1" -ForegroundColor Red
    exit 1
}
# ==============================================================================
# GLOBAL VARIABLES
# ==============================================================================
$script:SourcePath = ""
$script:OutputPath = ""
$script:IsBuilding = $false
$script:BuildJob = $null
$script:ProgressTimer = $null
$script:CertConfig = @{
    SignerName = ""
    Email = ""
    KeyLength = 2048
    HashAlgorithm = "SHA256"
}
# ==============================================================================
# CERTIFICATE CONFIGURATION DIALOG (WPF) - FIXED v3.4
# ==============================================================================
function Show-CertificateConfigDialog {
    param([System.Windows.Window]$owner)
    # Define XAML as [xml] type for stable parsing
    [xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
Title="Certificate Configuration"
Height="540" Width="580"
WindowStartupLocation="CenterOwner"
ResizeMode="NoResize"
WindowStyle="SingleBorderWindow"
Background="#252526">
    <Window.Resources>
        <!-- Fixed ComboBox Style - Dark BG, White Text -->
        <Style TargetType="ComboBox">
            <Setter Property="Height" Value="44"/>
            <Setter Property="Padding" Value="15,0"/>
            <Setter Property="FontFamily" Value="Segoe UI"/>
            <Setter Property="FontSize" Value="14"/>
            <Setter Property="Background" Value="#3C3C3F"/>
            <Setter Property="Foreground" Value="White"/>
            <Setter Property="BorderBrush" Value="#00B7C3"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="ItemContainerStyle">
                <Setter.Value>
                    <Style TargetType="ComboBoxItem">
                        <Setter Property="Background" Value="#2D2D30"/>
                        <Setter Property="Foreground" Value="White"/>
                        <Setter Property="Padding" Value="15,10"/>
                        <Setter Property="FontSize" Value="14"/>
                        <Style.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter Property="Background" Value="#0078D4"/>
                                <Setter Property="Foreground" Value="White"/>
                            </Trigger>
                            <Trigger Property="IsSelected" Value="True">
                                <Setter Property="Background" Value="#0078D4"/>
                                <Setter Property="Foreground" Value="White"/>
                            </Trigger>
                        </Style.Triggers>
                    </Style>
                </Setter.Value>
            </Setter>
        </Style>
        <!-- TextBox Style -->
        <Style TargetType="TextBox">
            <Setter Property="Height" Value="44"/>
            <Setter Property="Padding" Value="15,0"/>
            <Setter Property="FontFamily" Value="Segoe UI"/>
            <Setter Property="FontSize" Value="14"/>
            <Setter Property="Background" Value="#3C3C3F"/>
            <Setter Property="Foreground" Value="White"/>
            <Setter Property="BorderBrush" Value="#00B7C3"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="CaretBrush" Value="White"/>
        </Style>
    </Window.Resources>
    <Grid Margin="30">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <!-- Header -->
        <Border Grid.Row="0" Background="#0078D4" CornerRadius="8" Padding="25,18" Margin="0,0,0,25">
            <TextBlock Text="🔐 Code Signing Certificate"
                FontFamily="Segoe UI" FontSize="20" FontWeight="Bold"
                Foreground="White"/>
        </Border>
        <!-- Content -->
        <StackPanel Grid.Row="1">
            <TextBlock Text="Signer Name:" FontFamily="Segoe UI" FontSize="14"
                FontWeight="SemiBold" Foreground="#00B7C3" Margin="0,0,0,10"/>
            <TextBox x:Name="txtSigner"/>
            <TextBlock Text="Email Address:" FontFamily="Segoe UI" FontSize="14"
                FontWeight="SemiBold" Foreground="#00B7C3" Margin="0,25,0,10"/>
            <TextBox x:Name="txtEmail"/>
            <Grid Margin="0,25,0,0">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition/>
                    <ColumnDefinition Width="25"/>
                    <ColumnDefinition/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0">
                    <TextBlock Text="Encryption Strength:" FontFamily="Segoe UI" FontSize="14"
                        FontWeight="SemiBold" Foreground="#00B7C3" Margin="0,0,0,10"/>
                    <ComboBox x:Name="cmbKeyLength">
                        <ComboBoxItem Content="2048-bit" IsSelected="True"/>
                        <ComboBoxItem Content="3072-bit"/>
                        <ComboBoxItem Content="4096-bit"/>
                    </ComboBox>
                </StackPanel>
                <StackPanel Grid.Column="2">
                    <TextBlock Text="Hash Algorithm:" FontFamily="Segoe UI" FontSize="14"
                        FontWeight="SemiBold" Foreground="#00B7C3" Margin="0,0,0,10"/>
                    <ComboBox x:Name="cmbHash">
                        <ComboBoxItem Content="SHA256" IsSelected="True"/>
                        <ComboBoxItem Content="SHA384"/>
                        <ComboBoxItem Content="SHA512"/>
                    </ComboBox>
                </StackPanel>
            </Grid>
            <Border Background="#3C3C3F" CornerRadius="8" Padding="20" Margin="0,25,0,0" BorderBrush="#00B7C3" BorderThickness="1">
                <TextBlock Text="💡 Note: Higher key lengths provide better security but may take longer to generate."
                    FontFamily="Segoe UI" FontSize="12"
                    Foreground="#90CAF9" TextWrapping="Wrap"/>
            </Border>
        </StackPanel>
        <!-- Buttons -->
        <Grid Grid.Row="2" Margin="0,30,0,0">
            <Grid.ColumnDefinitions>
                <ColumnDefinition/>
                <ColumnDefinition Width="20"/>
                <ColumnDefinition/>
            </Grid.ColumnDefinitions>
            <Button x:Name="btnOK" Grid.Column="0" Content="✓ Create Certificate"
                Height="50" FontFamily="Segoe UI" FontSize="15" FontWeight="Bold"
                Background="#10B981" Foreground="White" BorderThickness="0"
                Cursor="Hand"/>
            <Button x:Name="btnCancel" Grid.Column="2" Content="✕ Cancel"
                Height="50" FontFamily="Segoe UI" FontSize="15" FontWeight="SemiBold"
                Background="#3C3C3F" Foreground="#B0B0B0" BorderThickness="1"
                BorderBrush="#3E3E42" Cursor="Hand"/>
        </Grid>
        <!-- Close Button -->
        <Button x:Name="btnClose" Content="✕"
            HorizontalAlignment="Right" VerticalAlignment="Top"
            Width="35" Height="35" Margin="0,0,0,0"
            Background="Transparent" Foreground="#B0B0B0" BorderThickness="0"
            FontFamily="Segoe UI" FontSize="18" FontWeight="Bold"
            Cursor="Hand"/>
    </Grid>
</Window>
"@
    # CRITICAL FIX: Use $dlg instead of $window to avoid collision
    $dlg = $null
    try {
        # CRITICAL FIX: Use Parse() instead of Load()
        $dlg = [System.Windows.Markup.XamlReader]::Parse($xaml.OuterXml)
        # NULL CHECK
        if ($null -eq $dlg) {
            throw "Failed to create dialog window - XAML parsing returned null"
        }
        if ($null -ne $owner) {
            $dlg.Owner = $owner
        }
        # Pre-fill values
        $txtSigner = $dlg.FindName("txtSigner")
        $txtEmail = $dlg.FindName("txtEmail")
        if ($null -ne $txtSigner) { $txtSigner.Text = $script:CertConfig.SignerName }
        if ($null -ne $txtEmail) { $txtEmail.Text = $script:CertConfig.Email }
        # Event Handlers
        $btnOK = $dlg.FindName("btnOK")
        $btnCancel = $dlg.FindName("btnCancel")
        $btnClose = $dlg.FindName("btnClose")
        # Hover effect for Close Button
        if ($null -ne $btnClose) {
            $btnClose.Add_MouseEnter({ $btnClose.Foreground = "White" })
            $btnClose.Add_MouseLeave({ $btnClose.Foreground = "#B0B0B0" })
            $btnClose.Add_Click({
                $dlg.DialogResult = $false
                $dlg.Close()
            })
        }
        if ($null -ne $btnOK) {
            $btnOK.Add_Click({
                $txtSigner = $dlg.FindName("txtSigner")
                $txtEmail = $dlg.FindName("txtEmail")
                $cmbKeyLength = $dlg.FindName("cmbKeyLength")
                $cmbHash = $dlg.FindName("cmbHash")
                if ([string]::IsNullOrEmpty($txtSigner.Text)) {
                    [System.Windows.MessageBox]::Show("Please enter a signer name.", "Validation Error",
                        [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Warning)
                    return
                }
                if ([string]::IsNullOrEmpty($txtEmail.Text)) {
                    [System.Windows.MessageBox]::Show("Please enter an email address.", "Validation Error",
                        [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Warning)
                    return
                }
                $script:CertConfig.SignerName = $txtSigner.Text
                $script:CertConfig.Email = $txtEmail.Text
                $script:CertConfig.KeyLength = [int]($cmbKeyLength.SelectedItem.Content -replace '-bit','')
                $script:CertConfig.HashAlgorithm = $cmbHash.SelectedItem.Content
                $dlg.DialogResult = $true
                $dlg.Close()
            })
        }
        if ($null -ne $btnCancel) {
            $btnCancel.Add_Click({
                $dlg.DialogResult = $false
                $dlg.Close()
            })
        }
        # FINAL NULL CHECK BEFORE SHOWDIALOG
        if ($null -ne $dlg) {
            $result = $dlg.ShowDialog()
            return $result
        } else {
            return $false
        }
    } catch {
        Write-Host "Error creating dialog: $($_.Exception.Message)" -ForegroundColor Red
        [System.Windows.MessageBox]::Show("Dialog Error: $($_.Exception.Message)", "Error",
            [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error)
        return $false
    }
}
# ==============================================================================
# CERTIFICATE HELPER FUNCTIONS
# ==============================================================================
function Get-OrCreateSigningCertificate {
    param(
        [string]$SignerName,
        [string]$Email,
        [int]$KeyLength,
        [string]$HashAlgorithm
    )
    $certStore = "Cert:\CurrentUser\My"
    $certSubject = "CN=$SignerName, E=$Email"
    $cert = Get-ChildItem -Path $certStore -CodeSigningCert | Where-Object {
        $_.Subject -eq $certSubject -and $_.NotAfter -gt (Get-Date)
    } | Select-Object -First 1
    if (-not $cert) {
        try {
            $cert = New-SelfSignedCertificate -Type CodeSigningCert `
                -Subject $certSubject `
                -CertStoreLocation $certStore `
                -KeyExportPolicy Exportable `
                -KeyLength $KeyLength `
                -KeyAlgorithm RSA `
                -HashAlgorithm $HashAlgorithm `
                -NotAfter (Get-Date).AddYears(5) `
                -ErrorAction Stop
        } catch {
            return $null
        }
    }
    return $cert
}
# ==============================================================================
# MAIN WPF WINDOW XAML
# ==============================================================================
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
Title="PowerEXE - Qvert.net"
Height="980" Width="1050"
WindowStartupLocation="CenterScreen"
ResizeMode="NoResize"
WindowStyle="SingleBorderWindow"
Background="#1E1E1E">
    <Window.Resources>
        <!-- Button Style -->
        <Style x:Key="ModernButton" TargetType="Button">
            <Setter Property="Height" Value="48"/>
            <Setter Property="Padding" Value="20,0"/>
            <Setter Property="FontFamily" Value="Segoe UI"/>
            <Setter Property="FontSize" Value="14"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border Background="{TemplateBinding Background}"
                            CornerRadius="10"
                            BorderThickness="{TemplateBinding BorderThickness}"
                            BorderBrush="{TemplateBinding BorderBrush}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter Property="Opacity" Value="0.85"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter Property="Opacity" Value="0.5"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <!-- TextBox Style -->
        <Style TargetType="TextBox">
            <Setter Property="Height" Value="46"/>
            <Setter Property="Padding" Value="18,0"/>
            <Setter Property="FontFamily" Value="Segoe UI"/>
            <Setter Property="FontSize" Value="14"/>
            <Setter Property="Background" Value="#3C3C3F"/>
            <Setter Property="Foreground" Value="White"/>
            <Setter Property="BorderBrush" Value="#3E3E42"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="CaretBrush" Value="White"/>
        </Style>
    </Window.Resources>
    <Grid>
        <Grid.RowDefinitions>
            <RowDefinition Height="75"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <!-- Title Bar -->
        <Border Grid.Row="0" Background="#0078D4" CornerRadius="0,0,12,12">
            <Border.Effect>
                <DropShadowEffect BlurRadius="15" ShadowDepth="0" Opacity="0.3"/>
            </Border.Effect>
            <Grid>
                <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="30,0,0,0">
                    <TextBlock Text="⚡" FontSize="32" Foreground="White" Margin="0,0,15,0"/>
                    <TextBlock Text="PowerEXE"
                        FontFamily="Segoe UI" FontSize="26" FontWeight="Bold"
                        Foreground="White" VerticalAlignment="Center"/>
                    <TextBlock Text="by Qvert.net"
                        FontFamily="Segoe UI" FontSize="15" FontStyle="Italic"
                        Foreground="#90CAF9"
                        VerticalAlignment="Center" Margin="15,0,0,0"/>
                </StackPanel>
                <Button x:Name="btnCloseWindow" Content="✕"
                    HorizontalAlignment="Right" VerticalAlignment="Center"
                    Width="45" Height="45" Margin="0,0,15,0"
                    Background="Transparent" Foreground="White" BorderThickness="0"
                    FontFamily="Segoe UI" FontSize="20" Cursor="Hand"
                    FontWeight="Bold"/>
            </Grid>
        </Border>
        <!-- Content Area -->
        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto"
            Margin="30,25,30,25">
            <StackPanel>
                <!-- Source Script Section -->
                <Border Background="#2D2D30" CornerRadius="12" Padding="25" Margin="0,0,0,20">
                    <Border.Effect>
                        <DropShadowEffect BlurRadius="10" ShadowDepth="0" Opacity="0.2"/>
                    </Border.Effect>
                    <StackPanel>
                        <TextBlock Text="📁 Source PowerShell Script"
                            FontFamily="Segoe UI" FontSize="17" FontWeight="Bold"
                            Foreground="#00B7C3" Margin="0,0,0,15"/>
                        <Grid>
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="20"/>
                                <ColumnDefinition Width="150"/>
                            </Grid.ColumnDefinitions>
                            <TextBox x:Name="txtSource" Grid.Column="0" IsReadOnly="True"/>
                            <Button x:Name="btnBrowseSource" Grid.Column="2" Content="📂 Browse..."
                                Style="{StaticResource ModernButton}"
                                Background="#0078D4" Foreground="White" BorderThickness="0"/>
                        </Grid>
                    </StackPanel>
                </Border>
                <!-- Output Directory Section -->
                <Border Background="#2D2D30" CornerRadius="12" Padding="25" Margin="0,0,0,20">
                    <Border.Effect>
                        <DropShadowEffect BlurRadius="10" ShadowDepth="0" Opacity="0.2"/>
                    </Border.Effect>
                    <StackPanel>
                        <TextBlock Text="📂 Output Directory"
                            FontFamily="Segoe UI" FontSize="17" FontWeight="Bold"
                            Foreground="#00B7C3" Margin="0,0,0,15"/>
                        <Grid>
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="20"/>
                                <ColumnDefinition Width="150"/>
                            </Grid.ColumnDefinitions>
                            <TextBox x:Name="txtOutput" Grid.Column="0" IsReadOnly="True"/>
                            <Button x:Name="btnBrowseOutput" Grid.Column="2" Content="📂 Browse..."
                                Style="{StaticResource ModernButton}"
                                Background="#0078D4" Foreground="White" BorderThickness="0"/>
                        </Grid>
                    </StackPanel>
                </Border>
                <!-- Metadata Section -->
                <Border Background="#2D2D30" CornerRadius="12" Padding="25" Margin="0,0,0,20">
                    <Border.Effect>
                        <DropShadowEffect BlurRadius="10" ShadowDepth="0" Opacity="0.2"/>
                    </Border.Effect>
                    <StackPanel>
                        <TextBlock Text="🏷️ EXE Metadata (Optional)"
                            FontFamily="Segoe UI" FontSize="17" FontWeight="Bold"
                            Foreground="#00B7C3" Margin="0,0,0,20"/>
                        <Grid>
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition/>
                                <ColumnDefinition Width="25"/>
                                <ColumnDefinition/>
                            </Grid.ColumnDefinitions>
                            <StackPanel Grid.Column="0">
                                <TextBlock Text="Product Name (File Description)"
                                    FontFamily="Segoe UI" FontSize="13"
                                    Foreground="#B0B0B0" Margin="0,0,0,10"/>
                                <TextBox x:Name="txtProductName"/>
                            </StackPanel>
                            <StackPanel Grid.Column="2">
                                <TextBlock Text="Product Version"
                                    FontFamily="Segoe UI" FontSize="13"
                                    Foreground="#B0B0B0" Margin="0,0,0,10"/>
                                <TextBox x:Name="txtVersion"/>
                            </StackPanel>
                        </Grid>
                        <TextBlock Text="Copyright" FontFamily="Segoe UI" FontSize="13"
                            Foreground="#B0B0B0" Margin="0,20,0,10"/>
                        <TextBox x:Name="txtCopyright"/>
                        <TextBlock Text="Internal Description" FontFamily="Segoe UI" FontSize="13"
                            Foreground="#B0B0B0" Margin="0,20,0,10"/>
                        <TextBox x:Name="txtDescription"/>
                        <TextBlock Text="Company Name (Info Only)" FontFamily="Segoe UI" FontSize="13"
                            Foreground="#B0B0B0" Margin="0,20,0,10"/>
                        <TextBox x:Name="txtCompany"/>
                    </StackPanel>
                </Border>
                <!-- Signing Section -->
                <Border Background="#2D2D30" CornerRadius="12" Padding="25" Margin="0,0,0,20">
                    <Border.Effect>
                        <DropShadowEffect BlurRadius="10" ShadowDepth="0" Opacity="0.2"/>
                    </Border.Effect>
                    <StackPanel>
                        <CheckBox x:Name="chkSign" Content="🔐 Sign EXE with Self-Signed Certificate"
                            FontFamily="Segoe UI" FontSize="15" FontWeight="SemiBold"
                            Foreground="#10B981" Margin="0,0,0,15" Cursor="Hand"/>
                        <TextBlock x:Name="lblCertInfo" Text="Configure signer name, email, and encryption settings"
                            FontFamily="Segoe UI" FontSize="13"
                            Foreground="#B0B0B0" Margin="35,0,0,0"
                            Visibility="Collapsed"/>
                    </StackPanel>
                </Border>
                <!-- Action Buttons -->
                <Grid Margin="0,0,0,25">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="210"/>
                        <ColumnDefinition Width="20"/>
                        <ColumnDefinition Width="190"/>
                        <ColumnDefinition Width="20"/>
                        <ColumnDefinition Width="130"/>
                    </Grid.ColumnDefinitions>
                    <Button x:Name="btnAuto" Grid.Column="0" Content="🔍 Auto-Detect Scripts"
                        Style="{StaticResource ModernButton}"
                        Background="#2D2D30" Foreground="#00B7C3"
                        BorderBrush="#00B7C3" BorderThickness="1"/>
                    <Button x:Name="btnBuild" Grid.Column="2" Content="⚙ Start Build"
                        Style="{StaticResource ModernButton}"
                        Background="#10B981" Foreground="White" BorderThickness="0"
                        FontSize="15"/>
                    <Button x:Name="btnExit" Grid.Column="4" Content="Exit"
                        Style="{StaticResource ModernButton}"
                        Background="#2D2D30" Foreground="#B0B0B0"
                        BorderBrush="#3E3E42" BorderThickness="1"/>
                </Grid>
                <!-- Progress Section -->
                <Border x:Name="pnlProgress" Background="#2D2D30" CornerRadius="12"
                    Padding="25" Margin="0,0,0,20" Visibility="Collapsed">
                    <Border.Effect>
                        <DropShadowEffect BlurRadius="10" ShadowDepth="0" Opacity="0.2"/>
                    </Border.Effect>
                    <StackPanel>
                        <TextBlock Text="⏳ Build Status"
                            FontFamily="Segoe UI" FontSize="17" FontWeight="Bold"
                            Foreground="#00B7C3" Margin="0,0,0,15"/>
                        <ProgressBar x:Name="progressBar" Height="32"
                            Background="#3C3C3F" BorderThickness="0"
                            IsIndeterminate="True"/>
                        <TextBlock x:Name="lblProgressText" Text="Compiling..."
                            FontFamily="Segoe UI" FontSize="14"
                            Foreground="#00B7C3"
                            HorizontalAlignment="Center" Margin="0,15,0,0"/>
                    </StackPanel>
                </Border>
                <!-- Log Section -->
                <Border Background="#2D2D30" CornerRadius="12" Padding="25">
                    <Border.Effect>
                        <DropShadowEffect BlurRadius="10" ShadowDepth="0" Opacity="0.2"/>
                    </Border.Effect>
                    <StackPanel>
                        <TextBlock Text="📋 Build Log"
                            FontFamily="Segoe UI" FontSize="17" FontWeight="Bold"
                            Foreground="#00B7C3" Margin="0,0,0,15"/>
                        <TextBox x:Name="logBox" Height="150" Padding="18"
                            FontFamily="Consolas" FontSize="12"
                            Background="#1E1E1E" Foreground="#B0B0B0"
                            BorderBrush="#3E3E42" BorderThickness="1"
                            TextWrapping="Wrap" AcceptsReturn="True"
                            VerticalScrollBarVisibility="Auto"
                            IsReadOnly="True"/>
                    </StackPanel>
                </Border>
            </StackPanel>
        </ScrollViewer>
        <!-- Status Bar -->
        <Border Grid.Row="2" Background="#2D2D30" Padding="30,18"
            BorderBrush="#3E3E42" BorderThickness="0,1,0,0">
            <Grid>
                <TextBlock x:Name="lblStatus" Text="✓ Ready"
                    FontFamily="Segoe UI" FontSize="15" FontWeight="SemiBold"
                    Foreground="#10B981" VerticalAlignment="Center"/>
                <TextBlock Text="PowerEXE v3.4"
                    FontFamily="Segoe UI" FontSize="12"
                    Foreground="#666666"
                    HorizontalAlignment="Right" VerticalAlignment="Center"/>
            </Grid>
        </Border>
    </Grid>
</Window>
"@
# ==============================================================================
# CREATE AND RUN WPF WINDOW
# ==============================================================================
try {
    # CRITICAL FIX: Use Parse() instead of Load()
    $window = [System.Windows.Markup.XamlReader]::Parse($xaml.OuterXml)
    # NULL CHECK
    if ($null -eq $window) {
        throw "Failed to create main window - XAML parsing returned null"
    }
    # Initialize log
    $logBox = $window.FindName("logBox")
    if ($null -eq $logBox) {
        throw "Failed to find logBox element in XAML"
    }
    $timestamp = Get-Date -Format 'HH:mm:ss'
    $logBox.AppendText("$timestamp PowerEXE initialized`n")
    $logBox.AppendText("$timestamp PowerShell $($PSVersionTable.PSVersion)`n")
    $logBox.AppendText("$timestamp Select source script and output directory`n`n")
    # ==============================================================================
    # EVENT HANDLERS
    # ==============================================================================
    # Close Window
    $btnClose = $window.FindName("btnCloseWindow")
    if ($null -ne $btnClose) {
        $btnClose.Add_Click({ $window.Close() })
    }
    # Browse Source
    $btnBrowseSource = $window.FindName("btnBrowseSource")
    if ($null -ne $btnBrowseSource) {
        $btnBrowseSource.Add_Click({
            $dialog = New-Object Microsoft.Win32.OpenFileDialog
            $dialog.Filter = "PowerShell Scripts (*.ps1)|*.ps1"
            $dialog.InitialDirectory = [Environment]::GetFolderPath("MyDocuments")
            if ($dialog.ShowDialog() -eq $true) {
                $script:SourcePath = $dialog.FileName
                $txtSource = $window.FindName("txtSource")
                if ($null -ne $txtSource) { $txtSource.Text = $dialog.FileName }
                $exeName = [System.IO.Path]::GetFileNameWithoutExtension($dialog.FileName)
                $txtProductName = $window.FindName("txtProductName")
                $txtDescription = $window.FindName("txtDescription")
                if ($null -ne $txtProductName -and [string]::IsNullOrEmpty($txtProductName.Text)) {
                    $txtProductName.Text = $exeName
                }
                if ($null -ne $txtDescription -and [string]::IsNullOrEmpty($txtDescription.Text)) {
                    $txtDescription.Text = "$exeName PowerShell Application"
                }
                $timestamp = Get-Date -Format 'HH:mm:ss'
                $logBox.AppendText("$timestamp Source selected: $([System.IO.Path]::GetFileName($dialog.FileName))`n")
                if ([string]::IsNullOrEmpty($script:OutputPath)) {
                    $script:OutputPath = Split-Path -Parent $dialog.FileName
                    $txtOutput = $window.FindName("txtOutput")
                    if ($null -ne $txtOutput) { $txtOutput.Text = $script:OutputPath }
                }
                $lblStatus = $window.FindName("lblStatus")
                if ($null -ne $lblStatus) {
                    $lblStatus.Text = "✓ Source script selected"
                    $lblStatus.Foreground = "#10B981"
                }
            }
        })
    }
    # Browse Output
    $btnBrowseOutput = $window.FindName("btnBrowseOutput")
    if ($null -ne $btnBrowseOutput) {
        $btnBrowseOutput.Add_Click({
            $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
            if ($dialog.ShowDialog() -eq "OK") {
                $script:OutputPath = $dialog.SelectedPath
                $txtOutput = $window.FindName("txtOutput")
                if ($null -ne $txtOutput) { $txtOutput.Text = $dialog.SelectedPath }
                $timestamp = Get-Date -Format 'HH:mm:ss'
                $logBox.AppendText("$timestamp Output directory set`n")
                $lblStatus = $window.FindName("lblStatus")
                if ($null -ne $lblStatus) {
                    $lblStatus.Text = "✓ Output directory set"
                    $lblStatus.Foreground = "#10B981"
                }
            }
        })
    }
    # Signing Checkbox
    $chkSign = $window.FindName("chkSign")
    if ($null -ne $chkSign) {
        $chkSign.Add_Checked({
            $result = Show-CertificateConfigDialog -owner $window
            if (-not $result) {
                $chkSign.IsChecked = $false
                $lblCertInfo = $window.FindName("lblCertInfo")
                if ($null -ne $lblCertInfo) { $lblCertInfo.Visibility = "Collapsed" }
            } else {
                $lblCertInfo = $window.FindName("lblCertInfo")
                if ($null -ne $lblCertInfo) {
                    $lblCertInfo.Text = "Certificate: $($script:CertConfig.SignerName) ($($script:CertConfig.Email)) - $($script:CertConfig.KeyLength)-bit $($script:CertConfig.HashAlgorithm)"
                    $lblCertInfo.Foreground = "#10B981"
                    $lblCertInfo.Visibility = "Visible"
                }
            }
        })
        $chkSign.Add_Unchecked({
            $lblCertInfo = $window.FindName("lblCertInfo")
            if ($null -ne $lblCertInfo) { $lblCertInfo.Visibility = "Collapsed" }
        })
    }
    # Auto Detect
    $btnAuto = $window.FindName("btnAuto")
    if ($null -ne $btnAuto) {
        $btnAuto.Add_Click({
            $timestamp = Get-Date -Format 'HH:mm:ss'
            $logBox.AppendText("$timestamp Searching for scripts...`n")
            $dirs = @([Environment]::GetFolderPath("MyDocuments"), [Environment]::GetFolderPath("Desktop"))
            foreach ($dir in $dirs) {
                if (Test-Path $dir) {
                    $files = Get-ChildItem -Path $dir -Filter "*.ps1" -ErrorAction SilentlyContinue | Select-Object -First 3
                    foreach ($f in $files) {
                        $logBox.AppendText("  Found: $($f.Name)`n")
                        if ([string]::IsNullOrEmpty($script:SourcePath)) {
                            $script:SourcePath = $f.FullName
                            $txtSource = $window.FindName("txtSource")
                            if ($null -ne $txtSource) { $txtSource.Text = $f.FullName }
                            $script:OutputPath = Split-Path -Parent $f.FullName
                            $txtOutput = $window.FindName("txtOutput")
                            if ($null -ne $txtOutput) { $txtOutput.Text = $script:OutputPath }
                            $exeName = [System.IO.Path]::GetFileNameWithoutExtension($f.FullName)
                            $txtProductName = $window.FindName("txtProductName")
                            $txtDescription = $window.FindName("txtDescription")
                            if ($null -ne $txtProductName) { $txtProductName.Text = $exeName }
                            if ($null -ne $txtDescription) { $txtDescription.Text = "$exeName PowerShell Application" }
                        }
                    }
                }
            }
            $lblStatus = $window.FindName("lblStatus")
            if ($null -ne $lblStatus) {
                if (-not [string]::IsNullOrEmpty($script:SourcePath)) {
                    $timestamp = Get-Date -Format 'HH:mm:ss'
                    $logBox.AppendText("$timestamp Auto-selected script`n")
                    $lblStatus.Text = "✓ Script auto-detected"
                    $lblStatus.Foreground = "#10B981"
                } else {
                    $timestamp = Get-Date -Format 'HH:mm:ss'
                    $logBox.AppendText("$timestamp No scripts found`n")
                }
            }
        })
    }
    # Build Function
    function Complete-Build {
        param($Success, $Message, $FilePath, $FileSize)
        $pnlProgress = $window.FindName("pnlProgress")
        if ($null -ne $pnlProgress) { $pnlProgress.Visibility = "Collapsed" }
        if ($null -ne $script:ProgressTimer) {
            $script:ProgressTimer.Stop()
            $script:ProgressTimer = $null
        }
        $script:IsBuilding = $false
        $buildBtn = $window.FindName("btnBuild")
        if ($null -ne $buildBtn) {
            $buildBtn.IsEnabled = $true
            $buildBtn.Background = "#10B981"
            $buildBtn.Content = "⚙ Start Build"
        }
        $timestamp = Get-Date -Format 'HH:mm:ss'
        $lblStatus = $window.FindName("lblStatus")
        if ($Success) {
            $logBox.AppendText("$timestamp Build successful!`n")
            if ($FilePath) {
                $logBox.AppendText("$timestamp Created: $FilePath ($FileSize KB)`n")
            }
            if ($null -ne $lblStatus) {
                $lblStatus.Text = "✓ Build complete!"
                $lblStatus.Foreground = "#10B981"
            }
            [System.Windows.MessageBox]::Show(
                "Build completed successfully!`n`nFile: $FilePath`nSize: $FileSize KB",
                "Success",
                [System.Windows.MessageBoxButton]::OK,
                [System.Windows.MessageBoxImage]::Information
            )
        } else {
            $logBox.AppendText("$timestamp ERROR: $Message`n")
            if ($null -ne $lblStatus) {
                $lblStatus.Text = "✗ Build failed"
                $lblStatus.Foreground = "#EF4444"
            }
            [System.Windows.MessageBox]::Show(
                "Build failed:`n$Message",
                "Error",
                [System.Windows.MessageBoxButton]::OK,
                [System.Windows.MessageBoxImage]::Error
            )
        }
    }
    # Build Button
    $btnBuild = $window.FindName("btnBuild")
    if ($null -ne $btnBuild) {
        $btnBuild.Add_Click({
            if ($script:IsBuilding) {
                [System.Windows.MessageBox]::Show("Build already in progress.", "Please Wait",
                    [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Warning)
                return
            }
            if ([string]::IsNullOrEmpty($script:SourcePath)) {
                [System.Windows.MessageBox]::Show("Please select a source script.", "Missing Source",
                    [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Warning)
                return
            }
            if ([string]::IsNullOrEmpty($script:OutputPath)) {
                [System.Windows.MessageBox]::Show("Please select output directory.", "Missing Output",
                    [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Warning)
                return
            }
            $exeName = [System.IO.Path]::GetFileNameWithoutExtension($script:SourcePath)
            $exePath = Join-Path $script:OutputPath "$exeName.exe"
            if (Test-Path $exePath) {
                $existingSize = [math]::Round((Get-Item $exePath).Length / 1KB, 2)
                $confirmOverwrite = [System.Windows.MessageBox]::Show(
                    "An EXE file with this name already exists:`n`nFile: $exePath`nSize: $existingSize KB`n`nDo you want to REPLACE it?",
                    "File Exists",
                    [System.Windows.MessageBoxButton]::YesNo,
                    [System.Windows.MessageBoxImage]::Question
                )
                if ($confirmOverwrite -ne "Yes") {
                    $timestamp = Get-Date -Format 'HH:mm:ss'
                    $logBox.AppendText("$timestamp Build cancelled by user`n")
                    return
                }
                try {
                    Remove-Item -Path $exePath -Force -ErrorAction Stop
                    $timestamp = Get-Date -Format 'HH:mm:ss'
                    $logBox.AppendText("$timestamp Removed existing EXE ($existingSize KB)`n")
                } catch {
                    [System.Windows.MessageBox]::Show(
                        "Failed to delete existing EXE file.`n`nError: $($_.Exception.Message)",
                        "Delete Failed",
                        [System.Windows.MessageBoxButton]::OK,
                        [System.Windows.MessageBoxImage]::Error
                    )
                    return
                }
            }
            $result = [System.Windows.MessageBox]::Show(
                "Ready to build:`n`nSource: $([System.IO.Path]::GetFileName($script:SourcePath))`nOutput: $exePath`n`nContinue?",
                "Confirm",
                [System.Windows.MessageBoxButton]::YesNo,
                [System.Windows.MessageBoxImage]::Question
            )
            if ($result -ne "Yes") { return }
            $script:IsBuilding = $true
            $btnBuild.IsEnabled = $false
            $btnBuild.Background = "#3C3C3F"
            $btnBuild.Content = "⚙ Building..."
            $lblStatus = $window.FindName("lblStatus")
            if ($null -ne $lblStatus) {
                $lblStatus.Text = "⚙ Building..."
                $lblStatus.Foreground = "#00B7C3"
            }
            $pnlProgress = $window.FindName("pnlProgress")
            if ($null -ne $pnlProgress) { $pnlProgress.Visibility = "Visible" }
            $timestamp = Get-Date -Format 'HH:mm:ss'
            $logBox.AppendText("`n$timestamp ========================================`n")
            $logBox.AppendText("$timestamp BUILD STARTED`n")
            $logBox.AppendText("$timestamp ========================================`n")
            # Progress animation
            $script:ProgressTimer = New-Object System.Windows.Threading.DispatcherTimer
            $script:ProgressTimer.Interval = [TimeSpan]::FromMilliseconds(500)
            $dots = 0
            $script:ProgressTimer.Add_Tick({
                $dots = ($dots + 1) % 4
                $lblProgressText = $window.FindName("lblProgressText")
                if ($null -ne $lblProgressText) {
                    $lblProgressText.Text = "Compiling" + ("." * $dots)
                }
            })
            $script:ProgressTimer.Start()
            # Prepare Signing
            $chkSign = $window.FindName("chkSign")
            $shouldSign = $null -ne $chkSign -and $chkSign.IsChecked
            $certThumbprint = $null
            if ($shouldSign) {
                $timestamp = Get-Date -Format 'HH:mm:ss'
                $logBox.AppendText("$timestamp Preparing code signing certificate...`n")
                $cert = Get-OrCreateSigningCertificate `
                    -SignerName $script:CertConfig.SignerName `
                    -Email $script:CertConfig.Email `
                    -KeyLength $script:CertConfig.KeyLength `
                    -HashAlgorithm $script:CertConfig.HashAlgorithm
                if ($cert) {
                    $certThumbprint = $cert.Thumbprint
                    $timestamp = Get-Date -Format 'HH:mm:ss'
                    $logBox.AppendText("$timestamp Certificate ready: $($cert.Subject)`n")
                } else {
                    $timestamp = Get-Date -Format 'HH:mm:ss'
                    $logBox.AppendText("$timestamp WARNING: Could not create certificate. Signing disabled.`n")
                    $shouldSign = $false
                }
            }
            $metadata = @{
                ProductName = $window.FindName("txtProductName").Text
                Version = $window.FindName("txtVersion").Text
                Copyright = $window.FindName("txtCopyright").Text
                Description = $window.FindName("txtDescription").Text
            }
            $script:BuildJob = Start-Job -ScriptBlock {
                param($src, $out, $meta, $signEnabled, $certThumbprint)
                try {
                    $null = Install-PackageProvider -Name NuGet -Force -WarningAction SilentlyContinue -ErrorAction SilentlyContinue 2>&1
                    Set-PSRepository -Name PSGallery -InstallationPolicy Trusted -WarningAction SilentlyContinue -ErrorAction SilentlyContinue 2>&1
                    if (-not (Get-Module -ListAvailable PS2EXE)) {
                        $null = Install-Module -Name PS2EXE -Scope CurrentUser -Force -WarningAction SilentlyContinue -ErrorAction Stop 2>&1
                    }
                    Import-Module PS2EXE -Force -WarningAction SilentlyContinue -ErrorAction Stop 2>&1
                    $exeName = [System.IO.Path]::GetFileNameWithoutExtension($src)
                    $exePath = Join-Path $out "$exeName.exe"
                    $params = @{
                        InputFile = $src
                        OutputFile = $exePath
                        NoConsole = $true
                        WarningAction = "SilentlyContinue"
                        ErrorAction = "SilentlyContinue"
                    }
                    if ($meta.ProductName) { $params.Title = $meta.ProductName }
                    if ($meta.Description) { $params.Description = $meta.Description }
                    if ($meta.Version) { $params.Version = $meta.Version }
                    if ($meta.Copyright) { $params.Copyright = $meta.Copyright }
                    Invoke-PS2EXE @params 2>&1
                    if (-not (Test-Path $exePath)) {
                        return @{ Success = $false; Error = "EXE file was not created" }
                    }
                    # SIGNING
                    if ($signEnabled -and $certThumbprint) {
                        try {
                            $cert = Get-ChildItem -Path "Cert:\CurrentUser\My" -CodeSigningCert |
                                Where-Object { $_.Thumbprint -eq $certThumbprint }
                            if ($cert) {
                                $null = Set-AuthenticodeSignature -FilePath $exePath -Certificate $cert `
                                    -TimestampServer "http://timestamp.digicert.com" -Force -ErrorAction Stop
                                $signStatus = "Signed"
                            } else {
                                $signStatus = "CertNotFound"
                            }
                        } catch {
                            $signStatus = "SigningFailed"
                        }
                    } else {
                        $signStatus = "Disabled"
                    }
                    $size = [math]::Round((Get-Item $exePath).Length / 1KB, 2)
                    return @{ Success = $true; Path = $exePath; Size = $size; SignStatus = $signStatus }
                } catch {
                    return @{ Success = $false; Error = $_.Exception.Message }
                }
            } -ArgumentList $script:SourcePath, $script:OutputPath, $metadata, $shouldSign, $certThumbprint
            # Monitor Job
            $monitorTimer = New-Object System.Windows.Threading.DispatcherTimer
            $monitorTimer.Interval = [TimeSpan]::FromSeconds(1)
            $monitorTimer.Add_Tick({
                if ($null -eq $script:BuildJob) {
                    Complete-Build -Success $false -Message "Build job was null"
                    $monitorTimer.Stop()
                    return
                }
                if ($script:BuildJob.State -eq 'Completed' -or $script:BuildJob.State -eq 'Failed') {
                    $jobResult = Receive-Job -Job $script:BuildJob -ErrorAction SilentlyContinue
                    Remove-Job -Job $script:BuildJob -Force -ErrorAction SilentlyContinue
                    $script:BuildJob = $null
                    $monitorTimer.Stop()
                    if ($null -eq $jobResult) {
                        Complete-Build -Success $false -Message "Build returned no result"
                    } elseif ($jobResult.Success) {
                        $timestamp = Get-Date -Format 'HH:mm:ss'
                        if ($jobResult.SignStatus) {
                            $logBox.AppendText("$timestamp Signing: $($jobResult.SignStatus)`n")
                        }
                        Complete-Build -Success $true -FilePath $jobResult.Path -FileSize $jobResult.Size
                    } else {
                        Complete-Build -Success $false -Message $jobResult.Error
                    }
                }
            })
            $monitorTimer.Start()
            $timestamp = Get-Date -Format 'HH:mm:ss'
            $logBox.AppendText("$timestamp Compiling in background...`n")
        })
    }
    # Exit Button
    $btnExit = $window.FindName("btnExit")
    if ($null -ne $btnExit) {
        $btnExit.Add_Click({ $window.Close() })
    }
    # Show Window
    $window.ShowDialog()
} catch {
    [System.Windows.MessageBox]::Show("Critical Error: $($_.Exception.Message)", "Application Error",
        [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error)
} finally {
    if ($null -ne $script:ProgressTimer) {
        $script:ProgressTimer.Stop()
    }
    if ($null -ne $script:BuildJob) {
        Remove-Job -Job $script:BuildJob -Force -ErrorAction SilentlyContinue
    }
}
