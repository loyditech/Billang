<div align="center">

<p>
  <img src="docs/readme/billang-header.svg" alt="BILLANG — Shared bills, made simpler" width="100%"/>
</p>

<br>

<p>
  <img src="https://img.shields.io/badge/Flutter-Mobile_App-2E7771?style=flat&logo=flutter&logoColor=white" height="25" alt="Flutter Mobile App"/>
  &nbsp;
  <img src="https://img.shields.io/badge/Dart-Application_Development-668A91?style=flat&logo=dart&logoColor=white" height="25" alt="Dart"/>
  &nbsp;
  <img src="https://img.shields.io/badge/Supabase-Backend-3F806F?style=flat&logo=supabase&logoColor=white" height="25" alt="Supabase"/>
  &nbsp;
  <img src="https://img.shields.io/badge/Android-Dorm_Living-9A718D?style=flat&logo=android&logoColor=white" height="25" alt="Android"/>
</p>

<p>
  <b>𝐑𝐄𝐂𝐎𝐑𝐃 &nbsp; › &nbsp; 𝐒𝐏𝐋𝐈𝐓 &nbsp; › &nbsp; 𝐓𝐑𝐀𝐂𝐊 &nbsp; › &nbsp; 𝐒𝐄𝐓𝐓𝐋𝐄</b>
</p>

<i>
  Shared bills shouldn't mean shared confusion.<br>
  Make every contribution easier to understand.
</i>

<br><br>

</div>

<h3 align="center">✦ 𝐏𝐑𝐎𝐉𝐄𝐂𝐓 𝐎𝐕𝐄𝐑𝐕𝐈𝐄𝐖 ✦</h3>

**Billang** is a mobile application designed to make shared dormitory utility expenses easier to organize and understand. It helps student roommates keep track of utility bills, estimate electricity costs from meter readings, divide shared expenses, and monitor contributions in one place.

Instead of relying only on scattered chat messages or manual calculations, Billang brings important bill details and payment progress together in a shared space. Whether a roommate is managing the bill or contributing their share, the goal is simple: **make shared expenses clearer, more organized, and easier to follow.**

<br>

<h3 align="center">✦ 𝐓𝐇𝐄 𝐏𝐔𝐑𝐏𝐎𝐒𝐄 ✦</h3>

> **Roommates share a space. They should be able to understand the bills, too.**

Billang aims to reduce confusion around shared dormitory expenses by helping students:

- Organize utility bill information in one convenient place.
- Estimate electricity expenses using room meter readings.
- Divide actual utility costs among roommates.
- Keep track of individual contributions and remaining balances.
- Review a clear summary of shared expenses.
- Stay aware of due dates and payment reminders.

At its core, Billang is about making shared responsibility easier to manage.

<br>

<h3 align="center">✦ 𝐇𝐎𝐖 𝐁𝐈𝐋𝐋𝐀𝐍𝐆 𝐖𝐎𝐑𝐊𝐒 ✦</h3>

<p align="center"><i>From the utility bill to a clearer view of everyone's share.</i></p>

<p align="center">
  <img src="docs/readme/billang-workflow.svg" alt="Billang workflow: record, split, track, and review" width="100%"/>
</p>

<br>


<h3 align="center">✦ 𝐒𝐘𝐒𝐓𝐄𝐌 𝐀𝐑𝐂𝐇𝐈𝐓𝐄𝐂𝐓𝐔𝐑𝐄 ✦</h3>

<p align="center">
  <i>An overview of how Billang's application and backend services work together.</i>
</p>

```mermaid
%%{init: {"theme": "base", "themeVariables": {
    "primaryColor": "transparent",
    "primaryTextColor": "currentColor",
    "primaryBorderColor": "currentColor",
    "lineColor": "currentColor",
    "secondaryColor": "transparent",
    "tertiaryColor": "transparent",
    "clusterBkg": "transparent",
    "clusterBorder": "currentColor"
}}}%%
flowchart LR
    subgraph USERS["USERS"]
        direction TB
        C(["👤 Collector"])
        R(["👥 Contributor"])
    end

    subgraph APP["BILLANG APPLICATION"]
        direction TB
        UI["Flutter + Dart<br/>Android Application"]

        E["Electricity Estimation<br/>Room Meter Readings"]
        S["Bill Splitting<br/>Shared Utility Costs"]
        T["Contribution Tracking<br/>Balances and Payments"]
        B["Billi<br/>Reminders and Receipts"]

        UI --> E
        UI --> S
        UI --> T
        UI --> B
    end

    subgraph BACKEND["SUPABASE BACKEND"]
        direction TB
        AUTH["Authentication<br/>Email and Password"]
        DB[("PostgreSQL<br/>Row-Level Security")]
    end

    C --> UI
    R --> UI

    UI <-->|Account access| AUTH
    UI <-->|Data queries and updates| DB

    L(["🏠 Landlord"]) -.->|Existing group chat| C
```

<br>

<h3 align="center">✦ 𝐑𝐎𝐋𝐄𝐒 ✦</h3>

<p align="center"><i>Different responsibilities, one shared goal.</i></p>

<p align="center">
  <img src="docs/readme/billang-roles.svg" alt="Billang contributor and collector roles" width="100%"/>
</p>

|      Role       | Main responsibility                                                                                                       |
| :-------------: | ------------------------------------------------------------------------------------------------------------------------- |
|  **Collector**  | Organizes the utility bill, manages the room's bill information, reviews each roommate's share, and tracks contributions. |
| **Contributor** | Checks their assigned share, stays updated on the bill, and records their contribution.                                   |

<br>

<h3 align="center">✦ 𝐅𝐄𝐀𝐓𝐔𝐑𝐄𝐒 &amp; 𝐅𝐔𝐍𝐂𝐓𝐈𝐎𝐍𝐀𝐋𝐈𝐓𝐈𝐄𝐒 ✦</h3>

|     | Feature                    | Description                                                                           |
| :-: | -------------------------- | ------------------------------------------------------------------------------------- |
| 🔐  | **Account Access**         | Sign in and manage access to a personal Billang account.                              |
| 🔑  | **Password Recovery**      | Request a password reset and create a new password through the recovery flow.         |
| 🏠  | **Room Bill Management**   | Keep shared dormitory utility expenses organized for the room.                        |
| ⚡  | **Electricity Estimation** | Estimate electricity usage costs using room meter readings.                           |
| 🧮  | **Bill Splitting**         | Calculate how much each roommate needs to contribute toward the actual bill.          |
| 💸  | **Contribution Tracking**  | Monitor recorded contributions and remaining balances.                                |
| 🧾  | **Bill Summary / Receipt** | Review a consolidated summary of the shared bill and contributions.                   |
| 🔔  | **Paalala ni Billi**       | Receive friendly reminders informed by bill due dates, balances, and the user's role. |
| 🧑‍🤝‍🧑  | **Roommate Roles**         | Support the different responsibilities of the collector and contributors.             |

<br>

<h3 align="center">✦ 𝐌𝐄𝐄𝐓 𝐁𝐈𝐋𝐋𝐈 ✦</h3>

<p align="center">
  <i>A little dorm buddy for the everyday bill routine.</i>
</p>

<p align="center">
  <img src="docs/readme/billie-wave.png" alt="Billi, Billang's friendly dorm companion" width="220"/>
</p>

**Billi** is Billang's friendly dorm companion. Through **Paalala ni Billi**, Billi helps make important bill reminders feel more approachable. Reminders can take account of details such as the due date, remaining balance, and whether the user is a collector or contributor. Billi represents the heart of the app: shared expenses are easier to handle when everyone knows what needs attention.

<br>

<h3 align="center">✦ 𝐓𝐄𝐂𝐇𝐍𝐎𝐋𝐎𝐆𝐘 𝐒𝐓𝐀𝐂𝐊 ✦</h3>

<p align="center"><i>The tools behind the Billang mobile experience.</i></p>

<table align="center">
  <tr>
    <td align="center" width="33%">
      <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/flutter/flutter-original.svg" alt="Flutter" width="54"/><br>
      <b>Flutter</b><br><sub>Cross-platform UI framework</sub>
    </td>
    <td align="center" width="33%">
      <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/dart/dart-original.svg" alt="Dart" width="54"/><br>
      <b>Dart</b><br><sub>Application programming language</sub>
    </td>
    <td align="center" width="33%">
      <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/supabase/supabase-original.svg" alt="Supabase" width="54"/><br>
      <b>Supabase</b><br><sub>Authentication and backend services</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/postgresql/postgresql-original.svg" alt="PostgreSQL" width="54"/><br>
      <b>PostgreSQL</b><br><sub>Relational data storage</sub>
    </td>
    <td align="center" width="33%">
      <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/android/android-original.svg" alt="Android" width="54"/><br>
      <b>Android</b><br><sub>Mobile platform</sub>
    </td>
    <td align="center" width="33%">
      <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/git/git-original.svg" alt="Git" width="54"/><br>
      <b>Git &amp; GitHub</b><br><sub>Version control and collaboration</sub>
    </td>
  </tr>
</table>

<br>

<h3 align="center">✦ 𝐏𝐑𝐎𝐉𝐄𝐂𝐓 𝐒𝐄𝐓𝐔𝐏 ✦</h3>

### 𝐏𝐑𝐄𝐑𝐄𝐐𝐔𝐈𝐒𝐈𝐓𝐄𝐒

- Flutter SDK
- Dart SDK (included with Flutter)
- Android Studio or Visual Studio Code
- Android emulator or Android device
- Git
- A configured Supabase project

### 𝐆𝐄𝐓𝐓𝐈𝐍𝐆 𝐒𝐓𝐀𝐑𝐓𝐄𝐃

**1. Clone the repository**

```bash
git clone https://github.com/loyditech/Billang.git
```

**2. Open the project folder**

```bash
cd Billang
```

**3. Install dependencies**

```bash
flutter pub get
```

**4. Configure Supabase**

Billang reads its Supabase configuration from compile-time environment values. Provide the project URL and publishable key using the configuration method used by your local development setup.

The app expects:

```text
SUPABASE_URL
SUPABASE_PUBLISHABLE_KEY
```

Do not commit local configuration files or privileged credentials. A publishable key is intended for client-side use, but database access must still be protected by appropriate Supabase Row-Level Security policies.

**5. Run the application**

```bash
flutter run
```

### 𝐕𝐀𝐋𝐈𝐃𝐀𝐓𝐄 𝐓𝐇𝐄 𝐏𝐑𝐎𝐉𝐄𝐂𝐓

Run the Dart and Flutter static analyzer:

```bash
flutter analyze
```

<br>

<h3 align="center">✦ 𝐖𝐇𝐘 𝐁𝐈𝐋𝐋𝐀𝐍𝐆? ✦</h3>

Dorm life comes with shared responsibilities, and utility bills are one of them. Billang was created to make those responsibilities less confusing by giving roommates a clearer way to understand expenses, contributions, and payment progress. We believe that managing shared bills should not add unnecessary stress to student life. **With Billang, the numbers become easier to follow, and the responsibility becomes easier to share.**


<br>

<h3 align="center">✦ 𝐌𝐄𝐄𝐓 𝐂𝐈𝐏𝐇𝐄𝐑𝐙 ✦</h3>



<table align="center" border="0">
  <tr>
    <td align="center" width="33%">
      <b>Kirsten Roan A. Dumlao</b><br><br>
      <a href="https://github.com/Kirstnnlx">
        <img src="https://img.shields.io/badge/GitHub-Kirstnnlx-24574F?style=flat&logo=github&logoColor=white" alt="Kirsten's GitHub"/>
      </a>
    </td>
    <td align="center" width="33%">
      <b>Kishean Carisse B. Auditor</b><br><br>
      <a href="https://github.com/carissseee">
        <img src="https://img.shields.io/badge/GitHub-carissseee-24574F?style=flat&logo=github&logoColor=white" alt="Kishean's GitHub"/>
      </a>
    </td>
    <td align="center" width="33%">
      <b>Geanne Margaret M. Calabia</b><br><br>
      <a href="https://github.com/ennage">
        <img src="https://img.shields.io/badge/GitHub-ennage-24574F?style=flat&logo=github&logoColor=white" alt="Geanne's GitHub"/>
      </a>
    </td>
  </tr>
</table>

<table align="center" border="0" width="66%">
  <tr>
    <td align="center" width="50%">
      <b>Fatima A. Pura</b><br><br>
      <a href="https://github.com/st-f4tima">
        <img src="https://img.shields.io/badge/GitHub-st--f4tima-24574F?style=flat&logo=github&logoColor=white" alt="Fatima's GitHub"/>
      </a>
    </td>
    <td align="center" width="50%">
      <b>Mark John Lloyd L. Ncinas</b><br><br>
      <a href="https://github.com/loyditech">
        <img src="https://img.shields.io/badge/GitHub-loyditech-24574F?style=flat&logo=github&logoColor=white" alt="Mark's GitHub"/>
      </a>
    </td>
  </tr>
</table>

<br><br>

<div align="center">

<p align="center">
  <img src="docs/readme/billie-receipt.png" width="92" alt="Billang icon"/>
</p>

<p><i>Shared bills, made simpler.</i></p>

<p>
  <img src="https://img.shields.io/badge/Dorm_Living-2E7771?style=flat" height="20" alt="Dorm Living"/>
  &nbsp;
  <img src="https://img.shields.io/badge/Shared_Expenses-C68B58?style=flat" height="20" alt="Shared Expenses"/>
  &nbsp;
  <img src="https://img.shields.io/badge/Student_Focused-9A718D?style=flat" height="20" alt="Student Focused"/>
</p>

<sub>Developed by Group Cipherz · CS 3104<br>Shared dormitory utility bills and electricity awareness.</sub>

</div>
