using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using Pillar.App.ViewModels;

namespace Pillar.App.Views;

public partial class ClipboardView : System.Windows.Controls.UserControl
{
    public ClipboardView() => InitializeComponent();

    /// <summary>Lets the (normally non-activating) island take keyboard focus while the search box is used.</summary>
    private void SearchBox_PreviewMouseDown(object sender, MouseButtonEventArgs e)
    {
        if (Window.GetWindow(this) is IslandWindow w) w.BeginTextInput();
    }

    private ClipboardRow? RowOf(object sender) => (sender as FrameworkElement)?.DataContext as ClipboardRow;

    private void Pin_Click(object sender, RoutedEventArgs e)
    {
        if (RowOf(sender) is { } row && DataContext is IslandViewModel vm) vm.TogglePinRow.Execute(row);
    }

    private void Delete_Click(object sender, RoutedEventArgs e)
    {
        if (RowOf(sender) is { } row && DataContext is IslandViewModel vm) vm.DeleteRow.Execute(row);
    }
}
