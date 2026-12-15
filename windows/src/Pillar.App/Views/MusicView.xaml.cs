using System.Windows;
using System.Windows.Input;
using Pillar.App.ViewModels;

namespace Pillar.App.Views;

public partial class MusicView : System.Windows.Controls.UserControl
{
    public MusicView() => InitializeComponent();

    private void Scrub_MouseUp(object sender, MouseButtonEventArgs e)
    {
        if (DataContext is not IslandViewModel vm || sender is not FrameworkElement bar || bar.ActualWidth <= 0) return;
        vm.SeekTo(e.GetPosition(bar).X / bar.ActualWidth);
    }
}
