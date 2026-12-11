import React from 'react';
import PropTypes from 'prop-types';
import { TableText } from '@patternfly/react-table';
import { Tooltip } from '@patternfly/react-core';
import {
  chart_theme_blue_ColorScale_100 as securityChartColor,
  chart_theme_blue_ColorScale_200 as bugfixChartColor,
  chart_theme_blue_ColorScale_300 as enhancementChartColor,
  t_global_icon_color_severity_minor_default as severityMinorColor,
  t_global_icon_color_severity_moderate_default as severityModerateColor,
  t_global_icon_color_severity_important_default as severityImportantColor,
  t_global_icon_color_severity_critical_default as severityCriticalColor,
} from '@patternfly/react-tokens';
import { translate as __ } from 'foremanReact/common/I18n';
import {
  BugIcon,
  SecurityIcon,
  EnhancementIcon,
  SquareIcon,
  QuestionCircleIcon,
} from '@patternfly/react-icons';
import { TranslatedAnchor } from '../Table/components/TranslatedPlural';

export const ErrataMapper = ({ data, id, errataCategory }) =>
  data.map(({ x: type, y: count }) =>
    <ErrataSummary count={count} type={type} key={`${count} ${type}`} id={id} errataCategory={errataCategory} />);

export const ErrataSummary = ({ type, count, errataCategory }) => {
  let ErrataIcon;
  let label;
  let url;
  let color;
  switch (type) {
  case 'security':
    label = __('Security');
    ErrataIcon = SecurityIcon;
    color = securityChartColor.var;
    url = (
      <TranslatedAnchor
        id="errata-card-security-count"
        style={{ marginLeft: '0.4rem' }}
        href={`#/Content/errata?type=security&show=${errataCategory}`}
        count={count}
        plural="security advisories"
        singular="security advisory"
        zeroMsg="# security advisories"
        ariaLabel={`${count} security advisories`}
      />
    );
    break;
  case 'recommended':
  case 'bugfix':
    label = __('Bugfix');
    ErrataIcon = BugIcon;
    color = bugfixChartColor.var;
    url = (
      <TranslatedAnchor
        id="errata-card-bugfix-count"
        style={{ marginLeft: '0.4rem' }}
        href={`#/Content/errata?type=bugfix&show=${errataCategory}`}
        count={count}
        plural="bug fixes"
        singular="bug fix"
        zeroMsg="# bug fixes"
        ariaLabel={`${count} bug fixes`}
      />
    );
    break;
  case 'enhancement':
  case 'optional':
    label = __('Enhancement');
    ErrataIcon = EnhancementIcon;
    color = enhancementChartColor.var;
    url = (
      <TranslatedAnchor
        id="errata-card-enhancement-count"
        style={{ marginLeft: '0.4rem' }}
        href={`#/Content/errata?type=enhancement&show=${errataCategory}`}
        count={count}
        plural="enhancements"
        singular="enhancement"
        zeroMsg="# enhancements"
        ariaLabel={`${count} enhancements`}
      />
    );
    break;
  default:
    label = __('Other');
    ErrataIcon = QuestionCircleIcon;
    color = 'var(--pf-t--global--icon--color--subtle)';
    url = (
      <TranslatedAnchor
        id="errata-card-other-count"
        style={{ marginLeft: '0.4rem' }}
        href={`#/Content/errata?type=other&show=${errataCategory}`}
        count={count}
        plural="others"
        singular="other"
        zeroMsg="# others"
        ariaLabel={`${count} others`}
      />
    );
  }
  if (!ErrataIcon) return null;

  return (
    <span style={{ whiteSpace: 'normal', fontSize: 'small' }}>
      <TableText>
        <SquareIcon size="sm" color={color} />
        <span style={{ marginLeft: '8px' }}>
          <Tooltip content={label} >
            <ErrataIcon />
          </Tooltip>
          {url}
        </span>
      </TableText>
    </span>
  );
};

ErrataSummary.propTypes = {
  type: PropTypes.string.isRequired,
  count: PropTypes.number.isRequired,
  errataCategory: PropTypes.string.isRequired,
};

export const ErrataType = ({ type }) => {
  let ErrataIcon;
  let label;
  let verticalAlign = '-0.125em';
  switch (type) {
  case 'security':
    label = __('Security');
    ErrataIcon = SecurityIcon;
    verticalAlign = '-0.2em';
    break;
  case 'recommended':
  case 'bugfix':
    label = __('Bugfix');
    ErrataIcon = BugIcon;
    break;
  case 'enhancement':
  case 'optional':
    label = __('Enhancement');
    ErrataIcon = EnhancementIcon;
    break;
  default:
    label = __('Other');
    ErrataIcon = QuestionCircleIcon;
  }
  if (!ErrataIcon) return null;


  return (
    <TableText wrapModifier="nowrap">
      <span style={{ marginRight: '4px' }}>
        <Tooltip content={label}>
          <ErrataIcon style={{ verticalAlign }} />
        </Tooltip>
      </span>
      {label}
    </TableText>
  );
};

ErrataType.propTypes = {
  type: PropTypes.string.isRequired,
};

export const ErrataSeverity = ({ severity }) => {
  let color;
  let label;

  switch (severity) {
  case 'Low':
    color = severityMinorColor.var;
    label = __('Low');
    break;
  case 'Moderate':
    color = severityModerateColor.var;
    label = __('Moderate');
    break;
  case 'Important':
    color = severityImportantColor.var;
    label = __('Important');
    break;
  case 'Critical':
    color = severityCriticalColor.var;
    label = __('Critical');
    break;
  default:
    label = __('N/A');
  }
  return (
    <TableText wrapModifier="nowrap">
      {color &&
        <span style={{ marginRight: '4px' }}>
          <Tooltip content={label} >
            <SecurityIcon color={color} style={{ verticalAlign: '-0.2em' }} />
          </Tooltip>
        </span>
      }
      {label}
    </TableText>
  );
};

ErrataSeverity.propTypes = {
  severity: PropTypes.string.isRequired,
};

