using System.Windows;
using System.Windows.Input;
using Pillar.App.ViewModels;

namespace Pillar.App.Views;

/// <summary>The keyboard-first command palette (Ctrl+Alt+K). It takes focus while open and closes as soon as it loses it.</summary>
public partial class PaletteWindow : Window
{
    private readonly IslandViewModel _vm;

    public PaletteWindow(IslandViewModel vm)
    {
        InitializeComponent();
        DataContext = _vm = vm;
        vm.Palette.CloseRequested += Hide;
    }

    public void ShowPalette()
    {
        _vm.Palette.Reset();
        var area = SystemParameters.WorkArea;
        Left = area.Left + (area.Width - Width) / 2;
        Top = area.Top + area.Height * 0.2;
        Show();
        Activate();
        Input.Focus();
        Input.SelectAll();
    }

    private void OnDeactivated(object? sender, EventArgs e) => Hide();

    private void OnKeyDown(object sender, KeyEventArgs e)
    {
        var ctrl = Keyboard.Modifiers == ModifierKeys.Control;
        switch (e.Key)
        {
            case Key.Escape: Hide(); e.Handled = true; break;
            case Key.Down: _vm.Palette.Move(1); ScrollIntoView(); e.Handled = true; break;
            case Key.Up: _vm.Palette.Move(-1); ScrollIntoView(); e.Handled = true; break;
            case Key.Enter: _vm.Palette.RunSelected(); e.Handled = true; break;
            case >= Key.D1 and <= Key.D9 when ctrl: _vm.Palette.RunAt(e.Key - Key.D1); e.Handled = true; break;
        }
    }

    private void OnListDoubleClick(object sender, MouseButtonEventArgs e) => _vm.Palette.RunSelected();

    private void ScrollIntoView()
    {
        if (List.SelectedItem is not null) List.ScrollIntoView(List.SelectedItem);
    }
}
