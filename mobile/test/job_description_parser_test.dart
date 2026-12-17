import 'package:flutter_test/flutter_test.dart';
import 'package:jobmatch_app/features/jobs/utils/job_description_parser.dart';

void main() {
  test('JobDescriptionParser strips JobNet multi-line chrome and footer', () {
    const rawJobNet = '''
Unit Head, Business Analytics
(Analyst)
Industry Leading Company
Doun Penh |   Phnom Penh
Login to view Salary
1 Post
Verified
This Job has been Verified as
Real by the Company.
Today
Recruiter active
8 hours ago
This Company is Actively
Hiring. Your CV will be Sent
Directly to the Company.
Apply Here
Sorry, Unable to Apply
x
55%
Please
Upload CV Attachment
, or update your
JobNet Profile
to at least 55%  of completion.
Upload CV
Update Profile
Ooops
, Your facebook log in failed. Please try again or log in using an email address only.
Sorry, unable to SignIn / Login using LinkedIn , check your local software installation; or please try another option here.
Experience level
Manager
Job Type
Full Time
Job Description
An Excellent Opportunity for ...
OVERALL PURPOSE:
The Unit Head, Business Analytics leads the Bank's analytics and reporting function.
RESPONSIBILITIES
:
- Lead and manage the Business Analyst Unit.
- Develop and execute the Bank's business analytics framework.
Apply Now
Allow Employers to find me
Report this Ad
More Similar Jobs
Head of Leasing
JF_Exp_Loc
VATTANAC PROPERTIES LTD
See More Jobs
''';

    final parsed = JobDescriptionParser.parse(
      rawDescription: rawJobNet,
      fallbackLocation: 'Phnom Penh',
    );

    final joined = parsed.paragraphs.join('\n');
    expect(joined, isNot(contains('Login to view Salary')));
    expect(joined, isNot(contains('facebook log in failed')));
    expect(joined, isNot(contains('LinkedIn')));
    expect(joined, isNot(contains('Upload CV')));
    expect(joined, isNot(contains('More Similar Jobs')));
    expect(joined, isNot(contains('Head of Leasing')));
    expect(joined, isNot(contains('JF_Exp_Loc')));

    expect(parsed.paragraphs, contains('## OVERALL PURPOSE'));
    expect(parsed.paragraphs, contains('## RESPONSIBILITIES'));
    expect(
      parsed.paragraphs,
      contains('• Lead and manage the Business Analyst Unit.'),
    );
    expect(
      parsed.paragraphs,
      contains('• Develop and execute the Bank\'s business analytics framework.'),
    );
  });
}
