using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;

namespace RushRevenueLauncher
{
    // Read from the active package so updating the game also updates Credits.
    sealed class PackageCredits : Form
    {
        const string Overview = "THIRD_PARTY_NOTICES.md";
        internal static string Installed(string root)
        {
            try {
                string tag = File.ReadAllText(Path.Combine(root, "current.txt")).Trim();
                if (!Regex.IsMatch(tag, @"^[a-zA-Z0-9_-]+$")) return null;
                string build = Path.Combine(root, tag);
                return File.Exists(Path.Combine(build, Overview)) ? build : null;
            } catch (IOException) { return null; }
            catch (UnauthorizedAccessException) { return null; }
            catch (ArgumentException) { return null; }
            catch (NotSupportedException) { return null; }
        }

        internal static string[] Documents(string build)
        {
            var paths = new List<string> { Overview };
            foreach (string pattern in new[] { @"licenses\*.txt", @"game\assets\atlas\*-OFL.txt",
                      @"rtx-engine\*.txt", @"rtx-engine\3rd-party-licenses.md", @"node_modules\ws\LICENSE" })
            {
                string folder = Path.GetDirectoryName(pattern);
                string directory = Path.Combine(build, folder);
                if (!Directory.Exists(directory)) continue;
                foreach (string file in Directory.GetFiles(directory, Path.GetFileName(pattern)).OrderBy(f => f))
                    paths.Add(Path.Combine(folder, Path.GetFileName(file)));
            }
            if (File.Exists(Path.Combine(build, "sbom.cdx.json"))) paths.Add("sbom.cdx.json");
            return paths.ToArray();
        }

        internal static void Browse(Form owner, string root)
        {
            string build = Installed(root);
            if (build == null) { MessageBox.Show(owner, "Install the latest package to read its credits.", "Credits"); return; }
            try { using (var dialog = new PackageCredits(build)) dialog.ShowDialog(owner); }
            catch (IOException error) { MessageBox.Show(owner, error.Message, "Credits"); }
            catch (UnauthorizedAccessException error) { MessageBox.Show(owner, error.Message, "Credits"); }
        }

        internal static void Verify(string build)
        {
            using (var dialog = new PackageCredits(build)) {
                var picker = dialog.Controls.OfType<ComboBox>().Single();
                var text = dialog.Controls.OfType<RichTextBox>().Single();
                if (picker.Items.Count < 3 || !text.Text.Contains("Windows " + Program.Kind)) throw new InvalidDataException("Missing credits overview");
                for (int i = 1; i < picker.Items.Count; ++i) {
                    picker.SelectedIndex = i;
                    if (text.Text.Length < 100) throw new InvalidDataException("Unreadable credits document");
                }
                if (!text.Text.Contains("CycloneDX")) throw new InvalidDataException("Missing software inventory");
            }
        }

        internal PackageCredits(string build)
        {
            Text = "Rush & Revenue Online  /  " + Program.Kind + " credits";
            StartPosition = FormStartPosition.CenterParent;
            Font = new Font("Segoe UI", 10);
            BackColor = Color.FromArgb(13, 29, 35);
            ForeColor = Color.WhiteSmoke;
            ClientSize = new Size(780, 540);
            MinimumSize = new Size(450, 320);
            Padding = new Padding(22);
            KeyPreview = true;
            KeyDown += (s,e) => { if (e.KeyCode == Keys.Escape) Close(); };
            var picker = new ComboBox { Dock = DockStyle.Top, DropDownStyle = ComboBoxStyle.DropDownList,
                AccessibleName = "Credits document", TabIndex = 0 };
            var text = new RichTextBox { Dock = DockStyle.Fill, ReadOnly = true, BackColor = Color.FromArgb(27, 48, 55),
                ForeColor = ForeColor, BorderStyle = BorderStyle.None, DetectUrls = true, AccessibleName = "Document text", TabIndex = 1 };
            var title = new Label { Dock = DockStyle.Top, Text = "Credits and licenses", Height = 44,
                ForeColor = Color.FromArgb(120, 201, 171), Font = new Font("Segoe UI Semibold", 16) };
            Controls.Add(text);
            Controls.Add(new Panel { Dock = DockStyle.Top, Height = 14 });
            Controls.Add(picker);
            Controls.Add(title);
            string[] documents = Documents(build);
            foreach (string file in documents)
                picker.Items.Add(file == Overview ? "Contributors and sources" : file == "sbom.cdx.json" ? "Software inventory (CycloneDX)" : file);
            picker.SelectedIndexChanged += (s,e) => {
                string file = documents[picker.SelectedIndex];
                try {
                    // The Reflex license uses Windows punctuation in its original bytes.
                    byte[] bytes = File.ReadAllBytes(Path.Combine(build, file));
                    try { text.Text = new UTF8Encoding(false, true).GetString(bytes); }
                    catch (DecoderFallbackException) { text.Text = Encoding.GetEncoding(1252).GetString(bytes); }
                    if (file == Overview) {
                        using (var heading = new Font("Segoe UI Semibold", 12))
                            foreach (Match m in Regex.Matches(text.Text, @"^#+ ([^\n]+)", RegexOptions.Multiline).Cast<Match>().Reverse()) {
                                text.Select(m.Index, m.Length);
                                text.SelectedText = m.Groups[1].Value;
                                text.Select(m.Index, m.Groups[1].Length);
                                text.SelectionColor = Color.FromArgb(242, 192, 90);
                                text.SelectionFont = heading;
                            }
                    }
                    text.Select(0,0);
                    text.ScrollToCaret();
                } catch (IOException error) { text.Text = error.Message; }
                catch (UnauthorizedAccessException error) { text.Text = error.Message; }
            };
            text.LinkClicked += (s,e) => {
                Uri uri;
                if (Uri.TryCreate(e.LinkText, UriKind.Absolute, out uri) && uri.Scheme == Uri.UriSchemeHttps) {
                    try { Process.Start(new ProcessStartInfo(uri.AbsoluteUri) { UseShellExecute = true }); }
                    catch (System.ComponentModel.Win32Exception error) { MessageBox.Show(this, error.Message, "Open source link"); }
                }
            };
            picker.SelectedIndex = 0;
        }
    }
}
